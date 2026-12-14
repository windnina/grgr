import SwiftUI
import AVFoundation

// MARK: - TTSManager
// 재생 상태를 추적해 겹침 방지. AVSpeechSynthesizerDelegate + AVAudioPlayerDelegate로 종료 감지.
// 개선사항:
//   1. 캐시 미스 시 on-device TTS 즉시 재생 + Google TTS 백그라운드 프리페치
//      → 첫 탭: 지연 없이 즉시 on-device 재생 / 두 번째 탭부터: 고품질 Google TTS 캐시 재생
//   2. 오디오 캐시: 한 번 받은 MP3를 메모리에 저장 → 이후 즉시 재생
//   3. play() 직전 세션 재활성화 + 반환값 체크 → 재생 실패 시 on-device TTS 폴백
//   4. 오디오 세션 인터럽션 핸들러 → 전화/다른 앱 사용 후 세션 자동 복구
//   5. Google TTS에 히라가나(reading) 우선 전달 → 한자 오독 방지
@Observable
final class TTSManager: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = TTSManager()

    var isPlaying = false
    var currentSpeakText: String = ""

    private var synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var currentTask: Task<Void, Never>?
    private var playbackId: Int = 0
    // ── 오디오 캐시: text → MP3 Data (메모리에만 보관, 앱 종료 시 소멸)
    private var audioCache: [String: Data] = [:]

    private let cachedJapaneseVoice: AVSpeechSynthesisVoice? = {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("ja") }
        return voices.first(where: { $0.quality == .premium })
            ?? voices.first(where: { $0.quality == .enhanced })
            ?? AVSpeechSynthesisVoice(language: "ja-JP")
    }()

    override init() {
        super.init()
        synthesizer.delegate = self
        setupAudioSession()
        warmUpSynthesizer()
        // 전화·다른 앱 오디오 인터럽션 후 세션 자동 복구
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleInterruption),
            name: AVAudioSession.interruptionNotification, object: nil)
        // 블루투스 단절 등 오디오 출력 기기 변경 시 세션 복구
        NotificationCenter.default.addObserver(
            self, selector: #selector(handleRouteChange),
            name: AVAudioSession.routeChangeNotification, object: nil)
    }

    private func setupAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
    }

    // synthesizer를 새로 만들어 굳은 상태 초기화
    private func recreateSynthesizer() {
        synthesizer.delegate = nil
        synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
    }

    @objc private func handleInterruption(_ notification: Notification) {
        guard let info = notification.userInfo,
              let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        if type == .ended {
            try? AVAudioSession.sharedInstance().setActive(true)
            // 인터럽션 후 synthesizer가 굳을 수 있으므로 재생성
            recreateSynthesizer()
        }
    }

    @objc private func handleRouteChange(_ notification: Notification) {
        guard let reasonValue = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: reasonValue) else { return }
        if reason == .oldDeviceUnavailable {
            // 블루투스 헤드폰 등 분리 → 세션 재활성화
            try? AVAudioSession.sharedInstance().setActive(true)
        }
    }

    private func warmUpSynthesizer() {
        // 짧은 무음 발화로 TTS 합성 엔진 파이프라인 미리 초기화
        // 단순 공백보다 실제 일본어 음소가 있어야 엔진이 더 완전히 준비됨
        let u = AVSpeechUtterance(string: "あ")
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

        currentTask?.cancel()
        currentTask = nil
        // 항상 세션 재활성화 (인터럽션·백그라운드 복귀 후 첫 발화 실패 방지)
        try? AVAudioSession.sharedInstance().setActive(true)
        // isSpeaking/isPaused 일 때만 stop (불필요한 상태 전환 방지)
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        player?.stop()
        player = nil
        playbackId += 1
        let myId = playbackId
        isPlaying = true
        currentSpeakText = text

        // ── 캐시 히트: Google TTS 고품질 오디오 즉시 재생
        if let cached = audioCache[text] {
            playAudioData(cached, id: myId)
            return
        }

        // ── 캐시 미스: 다음 run-loop에서 on-device TTS 발화
        // stopSpeaking 직후 즉시 speak() 하면 synthesizer 내부 상태가 미처 정리되지
        // 않아 묵음이 발생하는 iOS 버그 방지. Task로 한 사이클 뒤에 실행.
        Task { @MainActor [weak self] in
            guard let self, self.playbackId == myId else { return }
            self.speakOnDevice(text, id: myId)
        }

        guard !googleApiKey.isEmpty else { return }

        // 백그라운드 프리페치 — 현재 재생은 그대로 두고 캐시만 채움
        currentTask = Task {
            guard let url = URL(string: "https://texttospeech.googleapis.com/v1/text:synthesize?key=\(googleApiKey)") else { return }
            let body: [String: Any] = [
                "input": ["text": text],
                "voice": ["languageCode": "ja-JP", "name": "ja-JP-Neural2-B"],
                "audioConfig": ["audioEncoding": "MP3", "speakingRate": 0.9]
            ]
            guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else { return }
            var req = URLRequest(url: url, timeoutInterval: 5.0)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = bodyData

            do {
                let (data, _) = try await URLSession.shared.data(for: req)
                guard !Task.isCancelled else { return }
                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let audioContent = json["audioContent"] as? String,
                      let audioData = Data(base64Encoded: audioContent) else { return }
                await MainActor.run { [self] in
                    audioCache[text] = audioData   // 캐시 저장 — 다음 탭 시 즉시 재생
                }
            } catch { }
        }
    }

    // prepareToPlay()는 동기 함수 → 완료 즉시 play() 가능
    // play() 직전 세션 재활성화 → 인터럽션 후 첫 재생 실패 방지
    private func playAudioData(_ audioData: Data, id: Int) {
        guard playbackId == id else { return }
        guard let newPlayer = try? AVAudioPlayer(data: audioData, fileTypeHint: AVFileType.mp3.rawValue) else {
            speakOnDevice(currentSpeakText, id: id)
            return
        }
        newPlayer.delegate = self
        player = newPlayer
        newPlayer.prepareToPlay()
        try? AVAudioSession.sharedInstance().setActive(true)
        if !newPlayer.play() {
            // play() 실패 → on-device TTS 폴백
            speakOnDevice(currentSpeakText, id: id)
        }
    }

    // premium > enhanced > default 순으로 최고 품질 on-device 음성 사용
    private func speakOnDevice(_ text: String, id: Int) {
        guard playbackId == id else { return }
        // 발화 직전 세션 재활성화 (MP3 재생과 동일하게)
        try? AVAudioSession.sharedInstance().setActive(true)
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.5
        utterance.volume = 1.0
        utterance.voice = cachedJapaneseVoice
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
    @State private var sortOrder: WordSortOrder = .random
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
                    .padding(.top, UIDevice.current.userInterfaceIdiom == .pad ? 16 : 6)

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

                    wordListSection
                }

                .refreshable {
                    await store.loadData()
                    if sortOrder == .random { shuffledWords = store.words.shuffled() }
                }
                .onChange(of: store.highlightedWordId) { _, wordId in
                    guard let wordId else { return }
                    // 필터 초기화 (filterImportant, searchText 리셋 → filtered 재계산)
                    filterImportant = false
                    searchText = ""
                    // ★ 핵심 수정: sortedWords(실제 화면 순서) 기준으로 인덱스 계산
                    // store.words 기준으로 하면 랜덤 정렬 시 순서가 달라 loadedCount 부족
                    let targetIdx = sortedWords.firstIndex(where: { $0.id == wordId })
                        ?? store.words.firstIndex(where: { $0.id == wordId })
                        ?? 0
                    loadedCount = max(loadedCount, targetIdx + 1)
                    highlightedId = wordId
                    // 렌더링 2 사이클 대기 (loadedCount 증가 → 리스트 재렌더링 → 스크롤)
                    // 0.3s는 탭 전환 애니메이션이 긴 경우 부족 → 0.6s로 여유 확보
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        withAnimation { proxy.scrollTo(wordId, anchor: .center) }
                        // 스크롤 후 한 번 더 시도 (첫 시도가 렌더링 타이밍과 맞지 않을 경우 보완)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            proxy.scrollTo(wordId, anchor: .center)
                        }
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
            .onAppear {
                // 랜덤순 디폴트 — 최초 1회만 셔플 (이미 셔플된 경우 유지)
                if shuffledWords.isEmpty { shuffledWords = store.words.shuffled() }
                // TTS 엔진 미리 초기화 — 첫 탭 전에 warmUp 완료시켜 첫 재생 지연 방지
                // (TTSManager.shared는 lazy 싱글톤 → 여기서 접근해야 warmUp이 탭 전에 끝남)
                _ = TTSManager.shared
            }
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

    // ── 카드 목록 / 빈 상태 ──────────────────────────────
    @ViewBuilder private var wordListSection: some View {
        if store.isLoading {
            ProgressView("불러오는 중…").padding(.top, 60)
        } else if filtered.isEmpty {
            emptyStateView
        } else {
            LazyVStack(spacing: 10) {
                ForEach(displayedWords) { word in
                    wordCard(for: word)
                }
                if loadedCount < filtered.count {
                    Color.clear.frame(height: 1)
                        .onAppear { loadedCount = min(loadedCount + 50, filtered.count) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }

    @ViewBuilder private var emptyStateView: some View {
        let title: String = searchText.isEmpty
            ? (filterImportant ? "중요 단어가 없어요" : "단어가 없어요")
            : "검색 결과 없음"
        let desc: String = searchText.isEmpty
            ? (filterImportant ? "별표로 중요 단어를 표시하세요" : "+ 버튼으로 단어를 추가하세요")
            : "다른 키워드로 검색해보세요"
        ContentUnavailableView(title, systemImage: "book", description: Text(desc))
            .padding(.top, 40)
    }

    @ViewBuilder private func wordCard(for word: Word) -> some View {
        let expanded = expandedWordIds.contains(word.id)
        WordCard(
            word: word,
            onEdit: { editWord = word },
            isExpanded: expanded,
            onExpand: {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
                    _ = expandedWordIds.insert(word.id)
                }
            }
        )
        .id(word.id)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(highlightedId == word.id ? Color.blue : Color.clear, lineWidth: 2)
        )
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
            RoundedRectangle(cornerRadius: 18).fill(Color.white)
            contentLayer
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.01), radius: 8, x: 0, y: 2)
        .scaleEffect(tapScale)
    }

    // ── 콘텐츠 레이어 (버튼들) ──
    @ViewBuilder private var contentLayer: some View {
        HStack(alignment: .center, spacing: 0) {
            ttsButton
            actionButtons
        }
    }

    // ── TTS + 카드 열기 버튼 ──
    @ViewBuilder private var ttsButton: some View {
        Button {
            TTSManager.shared.speak(word.ttsText, googleApiKey: store.settings.googleTtsKey)
            if !isExpanded { onExpand?() }
            withAnimation(.easeIn(duration: 0.08)) { tapScale = 0.95 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { tapScale = 1.0 }
            }
        } label: {
            wordLabel
        }
        .buttonStyle(.plain)
    }

    // ── 단어 레이블 (단일 VStack — 뷰 교체 없이 콘텐츠만 변화)
    // 단어 Text가 항상 동일한 인스턴스로 존재 → 페이드 없이 위로 밀려 올라가는 효과
    @ViewBuilder private var wordLabel: some View {
        VStack(alignment: .leading, spacing: 4) {

            // ① 단어 + 히라가나 (항상 HStack 안에 존재 → offset과 함께 같이 올라감)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(mainText)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(Color.primary)
                if !subText.isEmpty {
                    Text(subText)
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                        .opacity(isExpanded ? 1 : 0)   // 레이아웃은 유지, 보임/숨김만 애니메이션
                }
            }
            // collapsed: offset으로 단어를 카드 세로 중앙으로 이동 (레이아웃/카드높이 불변)
            .offset(y: isExpanded ? 0 : 12)

            // ② 뜻: 닫힘=1줄 높이 확보(투명), 열림=전체 표시
            Text(meaningLine)
                .font(.subheadline)
                .foregroundStyle(Color(hex: "333333"))
                .lineLimit(isExpanded ? nil : 1)
                .fixedSize(horizontal: false, vertical: isExpanded)
                .opacity(isExpanded ? 1 : 0)

            // ③ 예문: 열림에서만
            if isExpanded && !word.notes.isEmpty {
                Text(word.notes)
                    .font(.caption)
                    .foregroundStyle(Color(hex: "999999"))
                    .padding(.top, 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.leading, 17)
        .padding(.trailing, 6)
        .contentShape(Rectangle())
        .animation(.spring(response: 0.38, dampingFraction: 0.78), value: isExpanded)
    }

    // ── 편집 · 중요표시 버튼 ──
    @ViewBuilder private var actionButtons: some View {
        HStack(spacing: 0) {
            Button { onEdit?() } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15))
                    .foregroundStyle(Color(hex: "dadae2"))
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())

            Button { Task { await store.toggleMemorized(word) } } label: {
                Image(systemName: "star.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(word.memorized ? Color.blue : Color(hex: "dadae2"))
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
        }
        .padding(.trailing, 6)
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
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.primary)
            Text(sub)
                .font(.footnote)
                .foregroundStyle(Color.secondary)
        }
    }
}
