import SwiftUI
import AVFoundation

// MARK: - TTSManager
// 재생 상태를 추적해 겹침 방지. AVSpeechSynthesizerDelegate + AVAudioPlayerDelegate로 종료 감지.
@Observable
final class TTSManager: NSObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = TTSManager()

    var isPlaying = false

    private let synthesizer = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: AVSpeechSynthesizerDelegate
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        isPlaying = false
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        isPlaying = false
    }

    // MARK: AVAudioPlayerDelegate
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        isPlaying = false
    }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        isPlaying = false
    }

    // MARK: - Speak (재생 중이면 무시)
    func speak(_ text: String, googleApiKey: String = "") {
        guard !text.isEmpty, !isPlaying else { return }

        synthesizer.stopSpeaking(at: .immediate)
        player?.stop()
        player = nil
        isPlaying = true

        guard !googleApiKey.isEmpty else {
            speakOnDevice(text)
            return
        }

        Task {
            guard let url = URL(string: "https://texttospeech.googleapis.com/v1/text:synthesize?key=\(googleApiKey)") else {
                await MainActor.run { speakOnDevice(text) }
                return
            }
            let body: [String: Any] = [
                "input": ["text": text],
                "voice": ["languageCode": "ja-JP", "name": "ja-JP-Neural2-B"],
                "audioConfig": ["audioEncoding": "MP3", "speakingRate": 0.9]
            ]
            guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else {
                await MainActor.run { speakOnDevice(text) }
                return
            }
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = bodyData

            do {
                let (data, _) = try await URLSession.shared.data(for: req)
                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let audioContent = json["audioContent"] as? String,
                      let audioData = Data(base64Encoded: audioContent) else {
                    await MainActor.run { speakOnDevice(text) }
                    return
                }
                await MainActor.run {
                    let session = AVAudioSession.sharedInstance()
                    try? session.setCategory(.playback, mode: .default, options: .duckOthers)
                    try? session.setActive(true)
                    guard let newPlayer = try? AVAudioPlayer(data: audioData, fileTypeHint: AVFileType.mp3.rawValue) else {
                        speakOnDevice(text)
                        return
                    }
                    newPlayer.delegate = self
                    player = newPlayer
                    newPlayer.play()
                }
            } catch {
                await MainActor.run { speakOnDevice(text) }
            }
        }
    }

    // premium > enhanced > default 순으로 최고 품질 on-device 음성 사용
    private func speakOnDevice(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: .duckOthers)
        try? session.setActive(true)

        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = 0.47
        utterance.volume = 1.0

        let japaneseVoices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("ja") }

        if let premium = japaneseVoices.first(where: { $0.quality == .premium }) {
            utterance.voice = premium
        } else if let enhanced = japaneseVoices.first(where: { $0.quality == .enhanced }) {
            utterance.voice = enhanced
        } else {
            utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        }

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
            .background(isSelected ? Color.blue : Color(hex: "e2e2e7"))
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

// MARK: - WordsView

struct WordsView: View {
    @EnvironmentObject var store: VocabStore
    @EnvironmentObject var tabBarState: TabBarStateManager
    @State private var showAdd = false
    @State private var editWord: Word? = nil
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var currentPage = 0
    @State private var filterImportant = false
    @FocusState private var searchFocused: Bool

    private let pageSize = 20
    private let buttonAreaHeight: CGFloat = 44

    var filtered: [Word] {
        let base: [Word] = searchText.isEmpty ? store.words : store.words.filter {
            $0.japanese.contains(searchText) ||
            $0.reading.contains(searchText) ||
            $0.meaning.contains(searchText)
        }
        return filterImportant ? base.filter { $0.memorized } : base
    }

    var totalPages: Int { max(1, (filtered.count + pageSize - 1) / pageSize) }

    var pagedWords: [Word] {
        let start = currentPage * pageSize
        let end   = min(start + pageSize, filtered.count)
        guard start < filtered.count else { return [] }
        return Array(filtered[start..<end])
    }

    private var totalWordCount: Int { store.words.count }
    private var memorizedWordPercent: Int {
        guard totalWordCount > 0 else { return 0 }
        return Int(Double(store.words.filter { $0.memorized }.count) / Double(totalWordCount) * 100)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {

                // ── 스크롤 콘텐츠 ──────────────────────────────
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
                            filterImportant = false; currentPage = 0
                        }
                        FilterPill(label: "중요", count: "(\(memorizedWordPercent)%)", icon: "star.fill", isSelected: filterImportant) {
                            filterImportant = true; currentPage = 0
                        }
                        Spacer()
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
                            ForEach(pagedWords) { word in
                                WordCard(word: word, onEdit: { editWord = word })
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)

                        if totalPages > 1 {
                            paginationBar.padding(.vertical, 16)
                        }
                    }
                }
                .onScrollGeometryChange(for: Double.self, of: { $0.contentOffset.y }) { old, new in
                    if new < 10 {
                        tabBarState.scrolledUp()
                    } else if new > old {
                        tabBarState.scrolledDown()
                    } else if new < old {
                        tabBarState.scrolledUp()
                    }
                }
                .refreshable {
                    await store.loadData()
                }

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
            .onChange(of: searchText) { _, _ in currentPage = 0 }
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

    // MARK: - Pagination

    private var paginationBar: some View {
        HStack(spacing: 20) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { currentPage -= 1 }
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(PressScaleStyle())
            .disabled(currentPage == 0)

            HStack(spacing: 6) {
                ForEach(pageRange(), id: \.self) { page in
                    Circle()
                        .fill(page == currentPage ? Color.blue : Color.secondary.opacity(0.3))
                        .frame(width: page == currentPage ? 8 : 6,
                               height: page == currentPage ? 8 : 6)
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.2)) { currentPage = page }
                        }
                }
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { currentPage += 1 }
            } label: {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
            }
            .buttonStyle(PressScaleStyle())
            .disabled(currentPage >= totalPages - 1)
        }
        .foregroundStyle(.primary)
    }

    private func pageRange() -> [Int] {
        let maxDots = 7
        guard totalPages > maxDots else { return Array(0..<totalPages) }
        let half = maxDots / 2
        let start = max(0, min(currentPage - half, totalPages - maxDots))
        return Array(start..<(start + maxDots))
    }
}

// MARK: - 눌림 애니메이션 ButtonStyle (앱 전체 공유)

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .animation(.easeInOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - WordCard

struct WordCard: View {
    let word: Word
    var onEdit: (() -> Void)? = nil
    @EnvironmentObject var store: VocabStore
    @State private var isPressed = false

    var body: some View {
        HStack(alignment: .center, spacing: 6) {

            // 텍스트 영역 — 탭하면 사운드 재생 (재생 중 추가 탭 차단)
            Button {
                TTSManager.shared.speak(word.japanese, googleApiKey: store.settings.googleTtsKey)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    // 1행: 일본어 + 히라가나 인라인 (줄바꿈 시 히라가나가 자연스럽게 이어짐)
                    Group {
                        if word.reading.isEmpty {
                            Text(word.japanese)
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(.primary)
                        } else {
                            Text(word.japanese)
                                .font(.system(size: 26, weight: .semibold))
                                .foregroundStyle(.primary)
                            + Text("  " + word.reading)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    // 2행: 한국어뜻 + 한자훈음 인라인 (동일 사이즈, 뜻 끝에 바로 이어짐)
                    Group {
                        let kmParts = word.km.split(separator: ",")
                            .map { String($0).trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                        let kmSuffix = (kmParts.isEmpty || word.km == word.meaning)
                            ? ""
                            : " (\(kmParts.joined(separator: "·")))"
                        (Text(word.meaning).foregroundStyle(Color(hex: "333333"))
                         + Text(kmSuffix).foregroundStyle(Color(hex: "aaaaaa")))
                            .font(.subheadline)
                    }
                    if !word.notes.isEmpty {
                        Text(word.notes).font(.caption2).foregroundStyle(.tertiary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .allowsHitTesting(!TTSManager.shared.isPlaying)

            // 우측 버튼 영역
            HStack(spacing: 0) {
                // 편집 버튼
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

                // 별표 (중요)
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
        }
        .padding(.vertical, 14)
        .padding(.leading, 17)
        .padding(.trailing, 6)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.01), radius: 8, x: 0, y: 2)
        // 카드 전체 눌림 피드백 — 스크롤과 충돌 없이 press 상태만 감지
        .scaleEffect(isPressed ? 0.97 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
        .onLongPressGesture(minimumDuration: 99, maximumDistance: 20) { } onPressingChanged: { pressing in
            isPressed = pressing
        }
    }
}
