import SwiftUI
import AVFoundation

// MARK: - TTSManager
// 재생 상태를 추적해 겹침 방지. AVSpeechSynthesizerDelegate + AVAudioPlayerDelegate로 종료 감지.
@Observable
final class TTSManager: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = TTSManager()

    var isPlaying = false
    var currentSpeakText: String = ""

    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var currentTask: Task<Void, Never>?
    // 각 재생마다 고유 ID — didCancel/didFinish가 현재 재생을 위한 것인지 확인
    private var playbackId: Int = 0
    // 매 재생마다 speechVoices() 전체 탐색을 피하기 위해 한 번만 캐싱
    private let cachedJapaneseVoice: AVSpeechSynthesisVoice? = {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("ja") }
        return voices.first(where: { $0.quality == .premium })
            ?? voices.first(where: { $0.quality == .enhanced })
            ?? AVSpeechSynthesisVoice(language: "ja-JP")
    }()

    override init() {
        super.init()
        synthesizer.delegate = self
        // 오디오 세션은 앱 실행 시 한 번만 설정 — 매번 setCategory/setActive 호출하면 끊김 발생
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        // 첫 번째 재생 실패 방지: 합성기 엔진 미리 초기화
        warmUpSynthesizer()
    }

    private func warmUpSynthesizer() {
        let u = AVSpeechUtterance(string: " ")
        u.volume = 0
        u.rate = AVSpeechUtteranceMaximumSpeechRate
        u.voice = cachedJapaneseVoice
        synthesizer.speak(u)
    }

    // MARK: AVSpeechSynthesizerDelegate
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        guard let id = utterance.accessibilityHint.flatMap(Int.init), id == playbackId else { return }
        isPlaying = false
        currentSpeakText = ""
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        // stop→restart 시 이전 utterance의 didCancel이 새 재생의 isPlaying을 false로 만들면 안 됨
        // playbackId가 불일치하면 무시 (stop→restart 시 id가 이미 증가됨)
        guard let id = utterance.accessibilityHint.flatMap(Int.init), id == playbackId else { return }
        isPlaying = false
        currentSpeakText = ""
    }

    // MARK: AVAudioPlayerDelegate
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        isPlaying = false
        currentSpeakText = ""
    }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        isPlaying = false
        currentSpeakText = ""
    }

    // MARK: - Speak
    func speak(_ text: String, googleApiKey: String = "") {
        guard !text.isEmpty else { return }

        // 진행 중인 Task(Google TTS 네트워크 요청 포함) 취소
        currentTask?.cancel()
        currentTask = nil
        synthesizer.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
        playbackId += 1
        isPlaying = true
        currentSpeakText = text

        guard !googleApiKey.isEmpty else {
            speakOnDevice(text, id: playbackId)
            return
        }

        currentTask = Task {
            guard let url = URL(string: "https://texttospeech.googleapis.com/v1/text:synthesize?key=\(googleApiKey)") else {
                await MainActor.run { [self] in speakOnDevice(text, id: self.playbackId) }
                return
            }
            let body: [String: Any] = [
                "input": ["text": text],
                "voice": ["languageCode": "ja-JP", "name": "ja-JP-Neural2-B"],
                "audioConfig": ["audioEncoding": "MP3", "speakingRate": 0.9]
            ]
            guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else {
                await MainActor.run { [self] in speakOnDevice(text, id: self.playbackId) }
                return
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = bodyData

            do {
                let (data, _) = try await URLSession.shared.data(for: req)
                guard !Task.isCancelled else { return }
                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let audioContent = json["audioContent"] as? String,
                      let audioData = Data(base64Encoded: audioContent) else {
                    await MainActor.run { [self] in speakOnDevice(text, id: self.playbackId) }
                    return
                }
                await MainActor.run {
                    guard let newPlayer = try? AVAudioPlayer(data: audioData, fileTypeHint: AVFileType.mp3.rawValue) else {
                        speakOnDevice(text, id: playbackId)
                        return
                    }
                    newPlayer.delegate = self
                    player = newPlayer
                    newPlayer.prepareToPlay()
                    newPlayer.play()
                }
            } catch {
                if !Task.isCancelled {
                    await MainActor.run { [self] in speakOnDevice(text, id: self.playbackId) }
                }
            }
        }
    }

    // premium > enhanced > default 순으로 최고 품질 on-device 음성 사용
    private func speakOnDevice(_ text: String, id: Int) {
        guard playbackId == id else { return }   // 재생 도중 더 새 요청이 왔으면 취소
        // 세션은 init에서 이미 설정 — 여기서 재설정하면 오히려 끊김 발생
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.5
        utterance.volume = 1.0
        utterance.voice = cachedJapaneseVoice
        // playbackId를 utterance에 태깅해 비동기 didCancel/didFinish가 이전 발화를 무시할 수 있게 함
        utterance.accessibilityHint = "\(id)"
        synthesizer.speak(utterance)
    }
}

// MARK: - FilterPill

struct FilterPill: View {
    let label: String
    let count: String
    let icon: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                }
                Text(label)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                if !count.isEmpty {
                    Text(count)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(isSelected ? Color.black : Color(hex: "e2e2e7"))
            .clipShape(Capsule())
        }
        .buttonStyle(PressScaleStyle())
    }
}

// MARK: - Color hex helper (module-wide)

extension Color {
    init(hex: String) {
        var rgb: UInt64 = 0
        Scanner(string: hex.hasPrefix("#") ? String(hex.dropFirst()) : hex).scanHexInt64(&rgb)
        self.init(
            red:   Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8)  & 0xFF) / 255,
            blue:  Double( rgb        & 0xFF) / 255
        )
    }
}

// MARK: - SortOrderIcon (등록순: 길이가 다른 3줄)

struct SortOrderIcon: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Capsule().frame(width: 16, height: 2.5)
            Capsule().frame(width: 11, height: 2.5)
            Capsule().frame(width: 7,  height: 2.5)
        }
    }
}

// MARK: - WordsView

// MARK: - SortOrder

enum WordSortOrder {
    case registered   // JSON 저장 순서
    case random       // 선택 시점에 셔플된 순서
}

struct WordsView: View {
    @EnvironmentObject var store: VocabStore
    @State private var showAdd = false
    @State private var editWord: Word? = nil
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var filterImportant = false
    @FocusState private var searchFocused: Bool

    private let buttonAreaHeight: CGFloat = 44
    @State private var loadedCount = 50
    @State private var highlightedId: String? = nil

    // ── 소팅 ──────────────────────────────────────────
    @State private var sortOrder: WordSortOrder = .registered
    @State private var shuffledWords: [Word] = []
    // 세션 동안 열린 카드 ID 유지 (앱 종료 전까지 닫히지 않음)
    @State private var expandedWordIds: Set<String> = []

    var sortedWords: [Word] {
        switch sortOrder {
        case .registered: return store.words
        case .random:
            // 순서는 셔플 배열 기준, 실제 데이터는 스토어에서 (중요표시 등 변경 즉시 반영)
            let freshMap = Dictionary(uniqueKeysWithValues: store.words.map { ($0.id, $0) })
            return shuffledWords.compactMap { freshMap[$0.id] }
        }
    }

    var filtered: [Word] {
        let base: [Word] = searchText.isEmpty ? sortedWords : sortedWords.filter {
            $0.japanese.contains(searchText) ||
            $0.reading.contains(searchText) ||
            $0.meaning.contains(searchText)
        }
        return filterImportant ? base.filter { $0.memorized } : base
    }

    var displayedWords: [Word] { Array(filtered.prefix(loadedCount)) }

    private var totalWordCount: Int { store.words.count }
    private var memorizedWordPercent: Int {
        guard totalWordCount > 0 else { return 0 }
        return Int(Double(store.words.filter { $0.memorized }.count) / Double(totalWordCount) * 100)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {

                // ── 스크롤 콘텐츠 ──────────────────────────────
                ScrollViewReader { proxy in
                ScrollView {
                    // 타이틀 (스크롤됨)
                    HStack {
                        Text("단어")
                            .font(.system(size: 34, weight: .bold))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)

                    // 필터 (스크롤됨)
                    HStack(spacing: 10) {
                        FilterPill(label: "전체", count: "\(totalWordCount)", icon: nil, isSelected: !filterImportant) {
                            filterImportant = false; loadedCount = 50
                        }
                        FilterPill(label: "중요", count: "\(store.words.filter { $0.memorized }.count)", icon: nil, isSelected: filterImportant) {
                            filterImportant = true; loadedCount = 50
                        }
                        Spacer()
                        // 소팅 토글 버튼 (오른쪽 끝)
                        Button {
                            if sortOrder == .random {
                                sortOrder = .registered
                            } else {
                                shuffledWords = store.words.shuffled()
                                sortOrder = .random
                            }
                            loadedCount = 50
                        } label: {
                            HStack(spacing: 5) {
                                Group {
                                    if sortOrder == .random {
                                        Image(systemName: "shuffle")
                                            .font(.system(size: 13, weight: .medium))
                                    } else {
                                        SortOrderIcon()
                                    }
                                }
                                .frame(width: 16)
                                Text(sortOrder == .random ? "랜덤순" : "등록순")
                                    .font(.system(size: 15, weight: .medium))
                            }
                            .foregroundStyle(Color.secondary)
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 7)
                    .padding(.bottom, 4)

                    // 빈 상태
                    if store.isLoading {
                        ProgressView("불러오는 중…").padding(.top, 60)
                    } else if filtered.isEmpty {
                        ContentUnavailableView(
                            searchText.isEmpty
                                ? (filterImportant ? "중요 단어가 없어요" : "단어가 없어요")
                                : "검색 결과 없음",
                            systemImage: "book",
                            description: Text(searchText.isEmpty
                                ? (filterImportant ? "별표로 중요 단어를 표시하세요" : "+ 버튼으로 단어를 추가하세요")
                                : "다른 키워드로 검색해보세요")
                        )
                        .padding(.top, 40)
                    } else {
                        // 카드 목록
                        LazyVStack(spacing: 10) {
                            ForEach(displayedWords) { word in
                                WordCard(
                                    word: word,
                                    isExpanded: expandedWordIds.contains(word.id),
                                    onExpand: {
                                        withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
                                            expandedWordIds.insert(word.id)
                                        }
                                    },
                                    onEdit: { editWord = word }
                                )
                                .id(word.id)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(highlightedId == word.id ? Color.blue : Color.clear, lineWidth: 2)
                                )
                            }
                            // 무한 스크롤 트리거 — 목록 끝에 도달하면 50개 추가 로딩
                            if loadedCount < filtered.count {
                                Color.clear.frame(height: 1)
                                    .onAppear {
                                        loadedCount = min(loadedCount + 50, filtered.count)
                                    }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                    }
                }

                .refreshable {
                    await store.loadData()
                    if sortOrder == .random { shuffledWords = store.words.shuffled() }
                }
                .onChange(of: store.highlightedWordId) { _, wordId in
                    guard let wordId else { return }
                    // 필터 초기화 후 해당 단어가 있는 페이지로 이동
                    filterImportant = false
                    searchText = ""
                    if let idx = store.words.firstIndex(where: { $0.id == wordId }) {
                        loadedCount = max(loadedCount, idx + 1)
                    }
                    highlightedId = wordId
                    // 약간 딜레이 후 스크롤 (페이지 렌더링 대기)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        withAnimation { proxy.scrollTo(wordId, anchor: .center) }
                        // 3초 후 하이라이트 제거
                        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                            highlightedId = nil
                            store.highlightedWordId = nil
                        }
                    }
                }
                } // ScrollViewReader

                // ── 고정 버튼 (우측 상단) — 검색 시 가로로 펼쳐짐 ─────────────
                HStack(spacing: 0) {
                    if showSearch {
                        HStack(spacing: 10) {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 15))
                                    .foregroundStyle(.secondary)
                                TextField("일본어·읽기·뜻 검색", text: $searchText)
                                    .focused($searchFocused)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                                if !searchText.isEmpty {
                                    Button { searchText = "" } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.secondary)
                                    }.buttonStyle(PressScaleStyle())
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .glassEffect(in: RoundedRectangle(cornerRadius: 22))

                            Button("취소") {
                                searchText = ""
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    showSearch = false
                                }
                                searchFocused = false
                            }
                            .foregroundStyle(.blue)
                            .buttonStyle(PressScaleStyle())
                        }
                        .padding(.horizontal, 16)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    } else {
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    showSearch = true
                                }
                            } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .frame(width: 44, height: 44)
                                    .glassEffect(in: Circle())
                            }
                            .buttonStyle(PressScaleStyle())

                            Button { showAdd = true } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 17, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .frame(width: 44, height: 44)
                                    .glassEffect(in: Circle())
                            }
                            .buttonStyle(PressScaleStyle())
                        }
                        .padding(.trailing, 16)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .frame(height: buttonAreaHeight)
                .padding(.top, 4)
                .onChange(of: showSearch) { _, v in if v { searchFocused = true } }
            }
            .background(Color(hex: "eff0f4").ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: searchText) { _, _ in loadedCount = 50 }
            .onChange(of: store.words.count) { _, _ in
                // 단어 추가/삭제 시 랜덤 목록도 갱신
                if sortOrder == .random { shuffledWords = store.words.shuffled() }
            }
            .sheet(isPresented: $showAdd) {
                AddWordView()
                    .environmentObject(store)
            }
            .sheet(item: $editWord) { w in
                AddWordView(editingWord: w)
                    .environmentObject(store)
            }
            .alert("오류", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("확인") { store.errorMessage = nil }
            } message: { Text(store.errorMessage ?? "") }
        }
    }

}

// MARK: - 눌림 애니메이션 ButtonStyle (앱 전체 공유)

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.82 : 1.0)
            .opacity(configuration.isPressed ? 0.7 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

// MARK: - WordCard

struct WordCard: View {
    let word: Word
    var onEdit: (() -> Void)? = nil
    /// 세션 단위로 외부(WordsView)에서 관리 — 한 번 열리면 앱 종료까지 유지
    var isExpanded: Bool = false
    var onExpand: (() -> Void)? = nil
    @EnvironmentObject var store: VocabStore
    @State private var isGlowing: Bool = false
    @State private var breathe: Bool = false
    @State private var tapScale: CGFloat = 1.0

    // ── 타입 추론 부담 분리용 computed properties ──

    private var mainText: String {
        word.japanese.isEmpty ? word.reading : word.japanese
    }
    private var subText: String {
        word.japanese.isEmpty ? "" : word.reading
    }
    private var kmSuffix: String {
        let kmParts = word.km.split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let hasKanji = word.japanese.unicodeScalars.contains {
            ($0.value >= 0x4E00 && $0.value <= 0x9FFF) ||
            ($0.value >= 0x3400 && $0.value <= 0x4DBF)
        }
        guard !kmParts.isEmpty, word.km != word.meaning, hasKanji else { return "" }
        return " (\(kmParts.joined(separator: "·")))"
    }
    private var meaningLine: String { word.meaning + kmSuffix }

    var body: some View {
        ZStack {
            // ── 카드 배경 ──
            RoundedRectangle(cornerRadius: 18).fill(Color.white)

            // ── TTS 재생 glow 애니메이션 ──
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.25, green: 0.45, blue: 1.0).opacity(0.16),
                        Color(red: 0.55, green: 0.2,  blue: 0.95).opacity(0.08)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .opacity(breathe ? 0.9 : 0.3)
                .animation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true), value: breathe)

                LinearGradient(
                    colors: [
                        Color(red: 0.55, green: 0.2,  blue: 0.95).opacity(0.16),
                        Color(red: 0.25, green: 0.45, blue: 1.0).opacity(0.08)
                    ],
                    startPoint: .topTrailing, endPoint: .bottomLeading
                )
                .opacity(breathe ? 0.3 : 0.9)
                .animation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true), value: breathe)
            }
            .opacity(isGlowing ? 1.0 : 0.0)
            .animation(.easeOut(duration: 0.45), value: isGlowing)

            // ── 콘텐츠 레이어 ──
            HStack(alignment: .center, spacing: 0) {

                // 메인 탭 영역: TTS 재생 + 카드 열기
                Button {
                    TTSManager.shared.speak(word.ttsText, googleApiKey: store.settings.googleTtsKey)
                    // 열려있으면 닫지 않음 — 사운드만 재생
                    if !isExpanded { onExpand?() }
                    // 탭 애니메이션
                    withAnimation(.easeIn(duration: 0.08)) { tapScale = 0.95 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { tapScale = 1.0 }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {

                        // ① 단어 (기본: 단어만 / 열림: 단어 + 히라가나 inline)
                        if isExpanded && !subText.isEmpty {
                            // 열림: 단어(크게) + 히라가나(작게) — AttributedString으로 합성
                            WordTitleView(main: mainText, sub: subText)
                        } else {
                            Text(mainText)
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(.primary)
                        }

                        // ② 한국어 뜻 + 한자훈음
                        // 닫힘: opacity(0) 으로 공간만 유지해 카드 높이 고정
                        // 열림: 완전히 표시
                        Text(meaningLine)
                            .font(.subheadline)
                            .foregroundStyle(Color(hex: "333333"))
                            .opacity(isExpanded ? 1.0 : 0.0)

                        // ③ 예문/노트 (열림 상태에서만 표시)
                        if isExpanded && !word.notes.isEmpty {
                            Text(word.notes)
                                .font(.caption)
                                .foregroundStyle(Color(hex: "999999"))
                                .padding(.top, 2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 14)
                    .padding(.leading, 17)
                    .padding(.trailing, 6)
                    .contentShape(Rectangle())
                    // 카드 높이 변화 애니메이션
                    .animation(.spring(response: 0.38, dampingFraction: 0.78), value: isExpanded)
                }
                .buttonStyle(.plain)

                // 액션 버튼 (편집 · 중요표시) — TTS와 독립된 hit-area
                HStack(spacing: 0) {
                    Button {
                        onEdit?()
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15))
                            .foregroundStyle(Color(hex: "dadae2"))
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleStyle())

                    Button {
                        Task { await store.toggleMemorized(word) }
                    } label: {
                        Image(systemName: "star.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(word.memorized ? .blue : Color(hex: "dadae2"))
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleStyle())
                }
                .padding(.trailing, 6)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.01), radius: 8, x: 0, y: 2)
        .scaleEffect(tapScale)
        .onAppear { breathe = true }
        .onChange(of: TTSManager.shared.isPlaying) { _, isPlaying in
            let isMyCard = TTSManager.shared.currentSpeakText == word.ttsText
            isGlowing = isPlaying && isMyCard
        }
        .onChange(of: TTSManager.shared.currentSpeakText) { _, _ in
            let isMyCard = TTSManager.shared.currentSpeakText == word.ttsText
            isGlowing = TTSManager.shared.isPlaying && isMyCard
        }
    }
}

// MARK: - WordTitleView
// Text + Text concatenation은 iOS 26에서 deprecated → 별도 View로 분리

private struct WordTitleView: View {
    let main: String
    let sub: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(main)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.primary)
            Text(sub)
                .font(.footnote)
                .foregroundStyle(Color.secondary)
        }
    }
}
