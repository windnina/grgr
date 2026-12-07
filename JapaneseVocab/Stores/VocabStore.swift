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
        guard let svc = service else { return }
        // 웹 호환 형식으로 저장
        let wrapper = VocabWrapper(
            vocab: words,
            memorized: words.filter { $0.memorized }.map { $0.japanese },
            savedAt: ISO8601DateFormatter().string(from: Date())
        )
        let vocabEncoder = JSONEncoder()
        vocabEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? vocabEncoder.encode(wrapper) else { return }
        do {
            let newSHA = try await svc.saveFile(
                path: wordsFilePath, content: data, sha: wordsSHA, message: "Update words")
            wordsSHA = newSHA
        } catch {
            errorMessage = "단어 저장 실패: \(error.localizedDescription)"
        }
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
        guard let svc = service,
              let data = try? JSONEncoder().encode(kanjis)
        else { return }
        do {
            let newSHA = try await svc.saveFile(
                path: kanjiFilePath, content: data, sha: kanjisSHA, message: "Update kanji")
            kanjisSHA = newSHA
        } catch {
            errorMessage = "한자 저장 실패: \(error.localizedDescription)"
        }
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
        guard let svc = service else { return }
        // 웹 호환 형식으로 저장
        let wrapper = SentencesWrapper(sentences: sentences)
        guard let data = try? JSONEncoder().encode(wrapper) else { return }
        do {
            let newSHA = try await svc.saveFile(
                path: sentencesFilePath, content: data, sha: sentencesSHA, message: "Update sentences")
            sentencesSHA = newSHA
        } catch {
            errorMessage = "문장 저장 실패: \(error.localizedDescription)"
        }
    }
}
