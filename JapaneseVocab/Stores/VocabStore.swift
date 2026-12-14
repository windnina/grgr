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

    // MARK: - Save 직렬화 + 디바운싱
    // 연속 토글/편집 시 GitHub API 과호출 방지:
    //   - 디바운스(500ms): 마지막 변경 후 500ms 내 추가 변경은 이전 예약을 취소하고 하나로 묶음
    //   - 체인: 디바운스가 끝난 실제 저장은 직렬화하여 SHA 충돌 방지
    //   - 재시도: 저장 실패 시 최대 4회 자동 재시도 (팝업 없이)
    private var wordsDebounceTask: Task<Void, Never>?
    private var kanjisDebounceTask: Task<Void, Never>?
    private var sentencesDebounceTask: Task<Void, Never>?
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
        guard !isLoading else { return }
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
        isLoading = false  // guard !isLoading 우회: 유저 전환 시 항상 재로드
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
        persistWords()
    }

    func updateWord(_ word: Word) async {
        guard let idx = words.firstIndex(where: { $0.id == word.id }) else { return }
        words[idx] = word
        persistWords()
    }

    func deleteWord(_ word: Word) async {
        words.removeAll { $0.id == word.id }
        persistWords()
    }

    func toggleMemorized(_ word: Word) async {
        guard let idx = words.firstIndex(where: { $0.id == word.id }) else { return }
        words[idx].memorized.toggle()
        persistWords()
    }

    func deleteWords(offsets: IndexSet, in list: [Word]) async {
        let toDelete = offsets.map { list[$0] }
        words.removeAll { w in toDelete.contains { $0.id == w.id } }
        persistWords()
    }

    private func persistWords() {
        // 500ms 디바운스: 연속 호출은 마지막 1번으로 묶음
        wordsDebounceTask?.cancel()
        wordsDebounceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            // 실제 저장은 체인으로 직렬화
            let prev = self.saveWordsChain
            self.saveWordsChain = Task { @MainActor in
                await prev.value
                await self.doSaveWords()
            }
        }
    }

    private func doSaveWords() async {
        guard let svc = service else { return }

        let localMemSet = Set(words.filter { $0.memorized }.map { $0.japanese })
        let iosAdded    = localMemSet.subtracting(initialMemorizedKeys)
        let iosRemoved  = initialMemorizedKeys.subtracting(localMemSet)

        for attempt in 1...4 {
            // 항상 최신 SHA + GitHub memorized 가져오기 (delta merge)
            var mergedMemSet = localMemSet
            if let (ghData, latestSHA) = try? await svc.fetchFile(path: wordsFilePath) {
                wordsSHA = latestSHA
                if let ghWrapper = try? JSONDecoder().decode(VocabWrapper.self, from: ghData),
                   let ghMem = ghWrapper.memorized, !ghMem.isEmpty {
                    mergedMemSet = Set(ghMem).union(iosAdded).subtracting(iosRemoved)
                }
            }
            for i in words.indices {
                words[i].memorized = mergedMemSet.contains(words[i].japanese)
            }
            initialMemorizedKeys = mergedMemSet

            let wrapper = VocabWrapper(vocab: words, memorized: Array(mergedMemSet),
                                       savedAt: ISO8601DateFormatter().string(from: Date()))
            let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            guard let data = try? enc.encode(wrapper) else { return }

            do {
                let newSHA = try await svc.saveFile(
                    path: wordsFilePath, content: data, sha: wordsSHA, message: "Update words")
                wordsSHA = newSHA
                return  // 성공
            } catch {
                if attempt < 4 {
                    // 실패 시 대기 후 재시도 (팝업 없음): 1s, 2s, 3s
                    try? await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
                } else {
                    showError("저장 실패")
                }
            }
        }
    }

    // MARK: - Kanji CRUD

    func addKanji(_ kanji: Kanji) async {
        kanjis.insert(kanji, at: 0)
        persistKanjis()
    }

    func deleteKanji(_ kanji: Kanji) async {
        kanjis.removeAll { $0.id == kanji.id }
        persistKanjis()
    }

    func toggleMemorizedKanji(_ kanji: Kanji) async {
        guard let idx = kanjis.firstIndex(where: { $0.id == kanji.id }) else { return }
        kanjis[idx].memorized.toggle()
        persistKanjis()
    }

    // 한자 탭 카드의 ★ 토글 — 등록 한자면 memorized, 단어 파생 한자면 word.kimp 일괄 수정
    func toggleKanjiCharImportant(_ char: String) async {
        // Case 1: kanji.json 등록 한자
        if let idx = kanjis.firstIndex(where: { $0.character.trimmingCharacters(in: .whitespaces) == char }) {
            kanjis[idx].memorized.toggle()
            persistKanjis()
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
        if changed { persistWords() }
    }

    private func persistKanjis() {
        kanjisDebounceTask?.cancel()
        kanjisDebounceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            let prev = self.saveKanjisChain
            self.saveKanjisChain = Task { @MainActor in
                await prev.value
                await self.doSaveKanjis()
            }
        }
    }

    private func doSaveKanjis() async {
        guard let svc = service else { return }
        for attempt in 1...4 {
            if let (_, latestSHA) = try? await svc.fetchFile(path: kanjiFilePath) {
                kanjisSHA = latestSHA
            }
            guard let data = try? JSONEncoder().encode(kanjis) else { return }
            do {
                let newSHA = try await svc.saveFile(
                    path: kanjiFilePath, content: data, sha: kanjisSHA, message: "Update kanji")
                kanjisSHA = newSHA
                return
            } catch {
                if attempt < 4 {
                    try? await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
                } else {
                    showError("저장 실패")
                }
            }
        }
    }

    // MARK: - Sentence CRUD

    func addSentence(_ sentence: Sentence) async {
        sentences.insert(sentence, at: 0)
        persistSentences()
    }

    func updateSentence(_ sentence: Sentence) async {
        guard let idx = sentences.firstIndex(where: { $0.id == sentence.id }) else { return }
        sentences[idx] = sentence
        persistSentences()
    }

    func deleteSentence(_ sentence: Sentence) async {
        sentences.removeAll { $0.id == sentence.id }
        persistSentences()
    }

    func toggleMemorizedSentence(_ sentence: Sentence) async {
        guard let idx = sentences.firstIndex(where: { $0.id == sentence.id }) else { return }
        sentences[idx].memorized.toggle()
        persistSentences()
    }

    private func persistSentences() {
        sentencesDebounceTask?.cancel()
        sentencesDebounceTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            let prev = self.saveSentencesChain
            self.saveSentencesChain = Task { @MainActor in
                await prev.value
                await self.doSaveSentences()
            }
        }
    }

    private func doSaveSentences() async {
        guard let svc = service else { return }
        for attempt in 1...4 {
            if let (_, latestSHA) = try? await svc.fetchFile(path: sentencesFilePath) {
                sentencesSHA = latestSHA
            }
            let wrapper = SentencesWrapper(sentences: sentences)
            guard let data = try? JSONEncoder().encode(wrapper) else { return }
            do {
                let newSHA = try await svc.saveFile(
                    path: sentencesFilePath, content: data, sha: sentencesSHA, message: "Update sentences")
                sentencesSHA = newSHA
                return
            } catch {
                if attempt < 4 {
                    try? await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
                } else {
                    showError("저장 실패")
                }
            }
        }
    }
}
