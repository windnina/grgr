import Foundation
import SwiftUI
import Combine

// 웹 호환 래퍼 구조체
private struct VocabWrapper: Codable {
    var vocab: [Word]
    var memorized: [String]?   // 웹 포맷: 없을 수도 있음 (kony 구버전은 [Bool]일 수 있어 try?로 처리)
    var savedAt: String?

    // persistWords()에서 명시적 초기화용
    init(vocab: [Word], memorized: [String]?, savedAt: String?) {
        self.vocab = vocab; self.memorized = memorized; self.savedAt = savedAt
    }

    enum CodingKeys: String, CodingKey { case vocab, memorized, savedAt }

    // 디코딩: memorized 타입이 [Bool] 등 불일치여도 nil로 처리해 vocab 디코딩 보호
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        vocab     = try c.decode([Word].self, forKey: .vocab)
        memorized = try? c.decode([String].self, forKey: .memorized)
        savedAt   = try? c.decode(String.self, forKey: .savedAt)
    }
}
private struct SentencesWrapper: Codable {
    var sentences: [Sentence]
}

@MainActor
final class VocabStore: ObservableObject {

    // MARK: - Published state

    @Published var words: [Word] = []
    @Published var kanjis: [Kanji] = []
    @Published var sentences: [Sentence] = []
    @Published var settings: AppSettings = .empty
    @Published var isLoading = false
    @Published var errorMessage: String? = nil
    @Published var highlightedWordId: String? = nil      // 위젯 딥링크용 (단어)
    @Published var highlightedSentenceId: String? = nil  // 위젯 딥링크용 (문장)

    // MARK: - Private SHAs (needed for GitHub PUT)

    private var wordsSHA: String? = nil
    private var kanjisSHA: String? = nil
    private var sentencesSHA: String? = nil

    // MARK: - Save serialization (SHA 충돌 방지 — 저장이 겹치면 체인으로 순차 실행)
    // await svc.saveFile() 중에 메인 액터가 풀려 두 번째 저장이 같은 SHA로 시작하면 GitHub가 422를 반환함.
    // 각 persist 호출은 이전 Task가 끝난 뒤 최신 SHA를 읽어 저장하도록 직렬화.
    private var saveWordsChain: Task<Void, Never> = Task {}
    private var saveKanjisChain: Task<Void, Never> = Task {}
    private var saveSentencesChain: Task<Void, Never> = Task {}

    /// GitHub에서 처음 로드한 memorized 상태 — 저장 시 delta merge 기준
    private var initialMemorizedKeys: Set<String> = []

    private let settingsKey = "vocabAppSettings_v1"

    // MARK: - User-aware file paths

    var wordsFilePath: String {
        settings.currentUser == "kony" ? "kony.json" : "vocab.json"
    }
    var sentencesFilePath: String {
        settings.currentUser == "kony" ? "kony_sentences.json" : "sentences.json"
    }
    var kanjiFilePath: String {
        settings.currentUser == "kony" ? "kony_kanji.json" : "kanji.json"
    }

    // MARK: - Init

    init() {
        loadSettings()
    }

    // MARK: - Settings

    func loadSettings() {
        guard let data = UserDefaults.standard.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data)
        else { return }
        settings = decoded
    }

    func saveSettings() {
        guard let encoded = try? JSONEncoder().encode(settings) else { return }
        UserDefaults.standard.set(encoded, forKey: settingsKey)
    }

    // MARK: - GitHub service

    private var service: GitHubService? {
        guard settings.isConfigured else { return nil }
        return GitHubService(
            token: settings.githubToken,
            owner: settings.githubOwner,
            repo: settings.githubRepo
        )
    }

    // MARK: - Error helper (5초 자동 사라짐)

    @MainActor
    private func showError(_ msg: String) {
        errorMessage = msg
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if errorMessage == msg { errorMessage = nil }
        }
    }

    // MARK: - Load all data

    func loadData() async {
        guard let svc = service else { return }
        isLoading = true
        errorMessage = nil

        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.fetchWords(svc) }
            group.addTask { await self.fetchKanjis(svc) }
            group.addTask { await self.fetchSentences(svc) }
        }

        isLoading = false
    }

    // MARK: - Switch user

    func switchUser(to user: String) async {
        guard user != settings.currentUser else { return }
        settings.currentUser = user
        saveSettings()
        // 기존 데이터 및 SHA 초기화
        words = []; kanjis = []; sentences = []
        wordsSHA = nil; kanjisSHA = nil; sentencesSHA = nil
        await loadData()
    }

    // MARK: - Private fetchers

    private func fetchWords(_ svc: GitHubService) async {
        do {
            let (data, sha) = try await svc.fetchFile(path: wordsFilePath)

            if let wrapper = try? JSONDecoder().decode(VocabWrapper.self, from: data) {
                var loaded = wrapper.vocab
                // 웹은 memorized:[String] 배열로 중요 단어를 별도 관리
                // → 이 배열이 있으면 각 단어의 mem 상태를 덮어씀 (소스 오브 트루스)
                if let memorizedArr = wrapper.memorized, !memorizedArr.isEmpty {
                    let memorizedSet = Set(memorizedArr)
                    for i in loaded.indices {
                        loaded[i].memorized = memorizedSet.contains(loaded[i].japanese)
                    }
                }
                words = loaded
            } else {
                words = (try? JSONDecoder().decode([Word].self, from: data)) ?? []
            }
            wordsSHA = sha
            // delta merge 기준 — 로드 직후 memorized 스냅샷 저장
            initialMemorizedKeys = Set(words.filter { $0.memorized }.map { $0.japanese })
        } catch GitHubError.fileNotFound {
            words = []; wordsSHA = nil
        } catch {
            // 로드 실패 시 조용히 무시 (취소·네트워크 오류 모두 포함)
        }
    }

    private func fetchKanjis(_ svc: GitHubService) async {
        do {
            let (data, sha) = try await svc.fetchFile(path: kanjiFilePath)
            kanjis = (try? JSONDecoder().decode([Kanji].self, from: data)) ?? []
            kanjisSHA = sha
        } catch GitHubError.fileNotFound {
            kanjis = []; kanjisSHA = nil
        } catch {
            // 로드 실패 시 조용히 무시
        }
    }

    private func fetchSentences(_ svc: GitHubService) async {
        do {
            let (data, sha) = try await svc.fetchFile(path: sentencesFilePath)
            // 웹 형식: {"sentences":[...]}
            if let wrapper = try? JSONDecoder().decode(SentencesWrapper.self, from: data) {
                sentences = wrapper.sentences
            } else {
                sentences = (try? JSONDecoder().decode([Sentence].self, from: data)) ?? []
            }
            sentencesSHA = sha
        } catch GitHubError.fileNotFound {
            sentences = []; sentencesSHA = nil
        } catch {
            // 로드 실패 시 조용히 무시
        }
    }

    // MARK: - Words CRUD

    func addWord(_ word: Word) async {
        words.insert(word, at: 0)
        await persistWords()
    }

    func updateWord(_ word: Word) async {
        guard let idx = words.firstIndex(where: { $0.id == word.id }) else { return }
        words[idx] = word
        await persistWords()
    }

    func deleteWord(_ word: Word) async {
        words.removeAll { $0.id == word.id }
        await persistWords()
    }

    func toggleMemorized(_ word: Word) async {
        guard let idx = words.firstIndex(where: { $0.id == word.id }) else { return }
        words[idx].memorized.toggle()
        await persistWords()
    }

    func deleteWords(offsets: IndexSet, in list: [Word]) async {
        let toDelete = offsets.map { list[$0] }
        words.removeAll { w in toDelete.contains { $0.id == w.id } }
        await persistWords()
    }

    private func persistWords() async {
        let prev = saveWordsChain
        saveWordsChain = Task { @MainActor in
            await prev.value
            guard let svc = self.service else { return }

            // ── memorized delta merge ──────────────────────────────────────────
            let localMemSet = Set(self.words.filter { $0.memorized }.map { $0.japanese })
            let iosAdded    = localMemSet.subtracting(self.initialMemorizedKeys)
            let iosRemoved  = self.initialMemorizedKeys.subtracting(localMemSet)

            // GitHub에서 최신 SHA + memorized 가져오기
            // SHA는 fetch 성공 시 항상 갱신 (memorized 비어있어도 갱신 필수)
            var mergedMemSet = localMemSet
            if let (ghData, latestSHA) = try? await svc.fetchFile(path: self.wordsFilePath) {
                self.wordsSHA = latestSHA   // ← memorized 여부와 무관하게 항상 최신 SHA로 갱신
                if let ghWrapper = try? JSONDecoder().decode(VocabWrapper.self, from: ghData),
                   let ghMem = ghWrapper.memorized, !ghMem.isEmpty {
                    let ghMemSet = Set(ghMem)
                    mergedMemSet = ghMemSet.union(iosAdded).subtracting(iosRemoved)
                }
            }

            // 병합 결과를 words 배열에 반영
            for i in self.words.indices {
                self.words[i].memorized = mergedMemSet.contains(self.words[i].japanese)
            }
            self.initialMemorizedKeys = mergedMemSet
            // ──────────────────────────────────────────────────────────────────

            // 웹 호환 형식으로 저장
            let wrapper = VocabWrapper(
                vocab: self.words,
                memorized: Array(mergedMemSet),
                savedAt: ISO8601DateFormatter().string(from: Date())
            )
            let vocabEncoder = JSONEncoder()
            vocabEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let data = try? vocabEncoder.encode(wrapper) else { return }
            do {
                let newSHA = try await svc.saveFile(
                    path: self.wordsFilePath, content: data, sha: self.wordsSHA, message: "Update words")
                self.wordsSHA = newSHA
            } catch {
                // 1초 후 SHA 재조회 + 1회 자동 재시도 (팝업 없이)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if let (_, retrySHA) = try? await svc.fetchFile(path: self.wordsFilePath) {
                    self.wordsSHA = retrySHA
                }
                do {
                    let retryData: Data = {
                        let w = VocabWrapper(vocab: self.words, memorized: Array(mergedMemSet),
                                             savedAt: ISO8601DateFormatter().string(from: Date()))
                        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
                        return (try? enc.encode(w)) ?? data
                    }()
                    let newSHA = try await svc.saveFile(
                        path: self.wordsFilePath, content: retryData, sha: self.wordsSHA, message: "Update words")
                    self.wordsSHA = newSHA
                } catch {
                    self.showError("단어 저장 실패")
                }
            }
        }
        await saveWordsChain.value
    }

    // MARK: - Kanji CRUD

    func addKanji(_ kanji: Kanji) async {
        kanjis.insert(kanji, at: 0)
        await persistKanjis()
    }

    func deleteKanji(_ kanji: Kanji) async {
        kanjis.removeAll { $0.id == kanji.id }
        await persistKanjis()
    }

    func toggleMemorizedKanji(_ kanji: Kanji) async {
        guard let idx = kanjis.firstIndex(where: { $0.id == kanji.id }) else { return }
        kanjis[idx].memorized.toggle()
        await persistKanjis()
    }

    // 한자 탭 카드의 ★ 토글 — 등록 한자면 memorized, 단어 파생 한자면 word.kimp 일괄 수정
    func toggleKanjiCharImportant(_ char: String) async {
        // Case 1: kanji.json 등록 한자
        if let idx = kanjis.firstIndex(where: { $0.character.trimmingCharacters(in: .whitespaces) == char }) {
            kanjis[idx].memorized.toggle()
            await persistKanjis()
            return
        }
        // Case 2: 단어 파생 — 현재 중요 여부 판단
        let isCurrentlyImportant = words.contains { word in
            let kimpChars = Set(word.kimp.split(separator: ",")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty })
            return kimpChars.contains(char)
        }
        // 중요 → 모든 단어 kimp에서 제거 / 미중요 → 포함 단어 kimp에 추가
        var changed = false
        for i in words.indices where words[i].japanese.contains(char) {
            var kimpSet = Set(words[i].kimp.split(separator: ",")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty })
            if isCurrentlyImportant { kimpSet.remove(char) } else { kimpSet.insert(char) }
            words[i].kimp = kimpSet.sorted().joined(separator: ",")
            changed = true
        }
        if changed { await persistWords() }
    }

    private func persistKanjis() async {
        let prev = saveKanjisChain
        saveKanjisChain = Task { @MainActor in
            await prev.value
            guard let svc = self.service else { return }
            // 항상 최신 SHA 조회 후 저장
            if let (_, latestSHA) = try? await svc.fetchFile(path: self.kanjiFilePath) {
                self.kanjisSHA = latestSHA
            }
            guard let data = try? JSONEncoder().encode(self.kanjis) else { return }
            do {
                let newSHA = try await svc.saveFile(
                    path: self.kanjiFilePath, content: data, sha: self.kanjisSHA, message: "Update kanji")
                self.kanjisSHA = newSHA
            } catch {
                // 1초 후 SHA 재조회 + 1회 자동 재시도 (팝업 없이)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if let (_, retrySHA) = try? await svc.fetchFile(path: self.kanjiFilePath) {
                    self.kanjisSHA = retrySHA
                }
                guard let retryData = try? JSONEncoder().encode(self.kanjis) else { return }
                do {
                    let newSHA = try await svc.saveFile(
                        path: self.kanjiFilePath, content: retryData, sha: self.kanjisSHA, message: "Update kanji")
                    self.kanjisSHA = newSHA
                } catch {
                    self.showError("한자 저장 실패")
                }
            }
        }
        await saveKanjisChain.value
    }

    // MARK: - Sentence CRUD

    func addSentence(_ sentence: Sentence) async {
        sentences.insert(sentence, at: 0)
        await persistSentences()
    }

    func updateSentence(_ sentence: Sentence) async {
        guard let idx = sentences.firstIndex(where: { $0.id == sentence.id }) else { return }
        sentences[idx] = sentence
        await persistSentences()
    }

    func deleteSentence(_ sentence: Sentence) async {
        sentences.removeAll { $0.id == sentence.id }
        await persistSentences()
    }

    func toggleMemorizedSentence(_ sentence: Sentence) async {
        guard let idx = sentences.firstIndex(where: { $0.id == sentence.id }) else { return }
        sentences[idx].memorized.toggle()
        await persistSentences()
    }

    private func persistSentences() async {
        let prev = saveSentencesChain
        saveSentencesChain = Task { @MainActor in
            await prev.value
            guard let svc = self.service else { return }
            // 항상 최신 SHA 조회 후 저장
            if let (_, latestSHA) = try? await svc.fetchFile(path: self.sentencesFilePath) {
                self.sentencesSHA = latestSHA
            }
            // 웹 호환 형식으로 저장
            let wrapper = SentencesWrapper(sentences: self.sentences)
            guard let data = try? JSONEncoder().encode(wrapper) else { return }
            do {
                let newSHA = try await svc.saveFile(
                    path: self.sentencesFilePath, content: data, sha: self.sentencesSHA, message: "Update sentences")
                self.sentencesSHA = newSHA
            } catch {
                // 1초 후 SHA 재조회 + 1회 자동 재시도 (팝업 없이)
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if let (_, retrySHA) = try? await svc.fetchFile(path: self.sentencesFilePath) {
                    self.sentencesSHA = retrySHA
                }
                let retryWrapper = SentencesWrapper(sentences: self.sentences)
                guard let retryData = try? JSONEncoder().encode(retryWrapper) else { return }
                do {
                    let newSHA = try await svc.saveFile(
                        path: self.sentencesFilePath, content: retryData, sha: self.sentencesSHA, message: "Update sentences")
                    self.sentencesSHA = newSHA
                } catch {
                    self.showError("문장 저장 실패")
                }
            }
        }
        await saveSentencesChain.value
    }
}
