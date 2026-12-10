import SwiftUI

// MARK: - HFlowLayout (줄바꿈 Layout)

struct HFlowLayout: Layout {
    var hSpacing: CGFloat = 0
    var vSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? UIScreen.main.bounds.width
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineH: CGFloat = 0
        for sv in subviews {
            let sz = sv.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { y += lineH + vSpacing; x = 0; lineH = 0 }
            x += sz.width + hSpacing
            lineH = max(lineH, sz.height)
        }
        return CGSize(width: maxW, height: y + lineH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxW = bounds.width
        var lines: [[(LayoutSubview, CGSize)]] = []
        var cur: [(LayoutSubview, CGSize)] = []
        var lineW: CGFloat = 0
        for sv in subviews {
            let sz = sv.sizeThatFits(.unspecified)
            if lineW > 0 && lineW + sz.width > maxW {
                lines.append(cur); cur = [(sv, sz)]; lineW = sz.width + hSpacing
            } else { cur.append((sv, sz)); lineW += sz.width + hSpacing }
        }
        if !cur.isEmpty { lines.append(cur) }
        var y = bounds.minY
        for line in lines {
            let lh = line.map { $0.1.height }.max() ?? 0
            var x = bounds.minX
            for (sv, sz) in line {
                sv.place(at: CGPoint(x: x, y: y + lh - sz.height), proposal: ProposedViewSize(sz))
                x += sz.width + hSpacing
            }
            y += lh + vSpacing
        }
    }
}

// MARK: - SentenceTextView (카드에서 후리가나 + 강조 표시)

struct SentenceTextView: View {
    let text: String
    let furiganaDict: [String: String]
    let emphasisSet: Set<Int>
    var fontSize: CGFloat = 26

    struct Segment: Identifiable {
        let id = UUID()
        let chars: String
        let startIndex: Int
        let isKanji: Bool
        let furigana: String?
    }

    private var segments: [Segment] {
        var result: [Segment] = []
        var idx = 0
        var strIdx = text.startIndex
        while strIdx < text.endIndex {
            let ch = text[strIdx]
            let v = ch.unicodeScalars.first!.value
            if v >= 0x4E00 && v <= 0x9FFF {
                // 연속 한자 그룹
                var group = String(ch)
                var nextIdx = text.index(after: strIdx)
                var groupLen = 1
                while nextIdx < text.endIndex {
                    let nc = text[nextIdx]
                    let nv = nc.unicodeScalars.first!.value
                    if nv >= 0x4E00 && nv <= 0x9FFF {
                        group.append(nc); groupLen += 1
                        nextIdx = text.index(after: nextIdx)
                    } else { break }
                }
                // 후리가나: 그룹 키 → 개별 키 조합 순서로 fallback
                let furi: String?
                if let f = furiganaDict[group], !f.isEmpty {
                    furi = f
                } else if group.count > 1 {
                    let combined = group.map { furiganaDict[String($0)] ?? "" }.joined()
                    furi = combined.isEmpty ? nil : combined
                } else {
                    let f = furiganaDict[group] ?? ""
                    furi = f.isEmpty ? nil : f
                }
                result.append(Segment(chars: group, startIndex: idx, isKanji: true, furigana: furi))
                idx += groupLen; strIdx = nextIdx
            } else {
                result.append(Segment(chars: String(ch), startIndex: idx, isKanji: false, furigana: nil))
                idx += 1; strIdx = text.index(after: strIdx)
            }
        }
        return result
    }

    private func isEmphasized(_ seg: Segment) -> Bool {
        (0..<seg.chars.count).contains { emphasisSet.contains(seg.startIndex + $0) }
    }

    var body: some View {
        HFlowLayout(hSpacing: 0, vSpacing: 0) {
            ForEach(segments) { seg in
                segmentView(seg)
            }
        }
    }

    @ViewBuilder
    private func segmentView(_ seg: Segment) -> some View {
        let emph = isEmphasized(seg)
        VStack(spacing: -2) {
            if seg.isKanji, let furi = seg.furigana {
                Text(furi)
                    .font(.system(size: fontSize * 0.42))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            // 강조: 글자 뒤에 색상 블록 (ZStack bottom-align)
            ZStack(alignment: .bottom) {
                if emph {
                    Rectangle()
                        .fill(Color(hex: "a0fcea"))
                        .frame(height: 9)
                        .offset(y: -2)
                }
                Text(seg.chars)
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .fixedSize()
            }
            // 베이스라인 고정용 placeholder
            Rectangle()
                .fill(Color.clear)
                .frame(height: 1)
        }
    }
}

// MARK: - 파일 공유 헬퍼

@ViewBuilder
private func sentFieldLabel(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.secondary)
}

/// 연속 한자 그룹 추출: "部屋は落葉" → ["部屋", "落葉"]
func extractSentenceKanjiGroups(from text: String) -> [String] {
    var groups: [String] = []
    var seen = Set<String>()
    var current = ""
    for ch in text {
        let v = ch.unicodeScalars.first!.value
        if v >= 0x4E00 && v <= 0x9FFF {
            current.append(ch)
        } else {
            if !current.isEmpty {
                if !seen.contains(current) { seen.insert(current); groups.append(current) }
                current = ""
            }
        }
    }
    if !current.isEmpty && !seen.contains(current) { groups.append(current) }
    return groups
}

// MARK: - SentencesView

struct SentencesView: View {
    @EnvironmentObject var store: VocabStore
    @State private var showAdd = false
    @State private var editingSentence: Sentence? = nil
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var filterImportant = false
    @FocusState private var searchFocused: Bool
    @State private var highlightedSentenceId: String? = nil

    private let buttonAreaHeight: CGFloat = 44

    // ── 소팅 ──────────────────────────────────────────
    @State private var sortOrder: WordSortOrder = .random
    @State private var shuffledSentences: [Sentence] = []

    var sortedSentences: [Sentence] {
        switch sortOrder {
        case .registered: return store.sentences
        case .random:
            // 순서는 셔플 배열 기준, 실제 데이터는 스토어에서 (중요표시 변경 즉시 반영)
            let freshMap = Dictionary(uniqueKeysWithValues: store.sentences.map { ($0.id, $0) })
            return shuffledSentences.compactMap { freshMap[$0.id] }
        }
    }

    var filtered: [Sentence] {
        let base: [Sentence] = searchText.isEmpty ? sortedSentences : sortedSentences.filter {
            $0.japanese.contains(searchText) ||
            $0.reading.contains(searchText) ||
            $0.meaning.contains(searchText)
        }
        return filterImportant ? base.filter { $0.memorized } : base
    }

    private var totalSentenceCount: Int { store.sentences.count }
    private var memorizedSentencePercent: Int {
        guard totalSentenceCount > 0 else { return 0 }
        return Int(Double(store.sentences.filter { $0.memorized }.count) / Double(totalSentenceCount) * 100)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {

                ScrollViewReader { proxy in
                ScrollView {
                    HStack {
                        Text("문장").font(.system(size: 34, weight: .bold))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)

                    HStack(spacing: 10) {
                        FilterPill(label: "전체", count: "\(totalSentenceCount)", icon: nil, isSelected: !filterImportant) {
                            filterImportant = false
                        }
                        FilterPill(label: "중요", count: "\(store.sentences.filter(\.memorized).count)", icon: nil, isSelected: filterImportant) {
                            filterImportant = true
                        }
                        Spacer()
                        // 소팅 토글 버튼 (오른쪽 끝)
                        Button {
                            if sortOrder == .random {
                                sortOrder = .registered
                            } else {
                                shuffledSentences = store.sentences.shuffled()
                                sortOrder = .random
                            }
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

                    if store.isLoading {
                        ProgressView("불러오는 중…").padding(.top, 60)
                    } else if filtered.isEmpty {
                        ContentUnavailableView(
                            searchText.isEmpty
                                ? (filterImportant ? "중요 문장이 없어요" : "문장이 없어요")
                                : "검색 결과 없음",
                            systemImage: "text.bubble",
                            description: Text(searchText.isEmpty
                                ? (filterImportant ? "별표로 중요 문장을 표시하세요" : "+ 버튼으로 문장을 추가하세요")
                                : "다른 키워드로 검색해보세요")
                        )
                        .padding(.top, 40)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filtered) { sentence in
                                SentenceRow(
                                    sentence: sentence,
                                    isHighlighted: highlightedSentenceId == sentence.id,
                                    onEdit: { editingSentence = sentence }
                                )
                                .id(sentence.id)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 20)
                    }
                }

                .refreshable {
                    await store.loadData()
                    if sortOrder == .random { shuffledSentences = store.sentences.shuffled() }
                }
                .onChange(of: store.highlightedSentenceId) { _, sentenceId in
                    guard let sentenceId else { return }
                    filterImportant = false
                    searchText = ""
                    highlightedSentenceId = sentenceId
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        withAnimation { proxy.scrollTo(sentenceId, anchor: .center) }
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        highlightedSentenceId = nil
                        store.highlightedSentenceId = nil
                    }
                }
                } // ScrollViewReader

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
                                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                    }.buttonStyle(PressScaleStyle())
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .glassEffect(in: RoundedRectangle(cornerRadius: 22))

                            Button("취소") {
                                searchText = ""
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { showSearch = false }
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
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { showSearch = true }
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
                // 랜덤순 디폴트 — 최초 1회만 셔플
                if shuffledSentences.isEmpty { shuffledSentences = store.sentences.shuffled() }
            }
            .sheet(isPresented: $showAdd) {
                AddWordView(initialTab: 1).environmentObject(store)
            }
            .sheet(item: $editingSentence) { sentence in
                EditSentenceView(sentence: sentence).environmentObject(store)
            }
        }
    }
}

// MARK: - SentenceRow

struct SentenceRow: View {
    let sentence: Sentence
    var isHighlighted: Bool = false
    var onEdit: (() -> Void)? = nil
    @EnvironmentObject var store: VocabStore
    @State private var isGlowing: Bool = false
    @State private var breathe: Bool = false
    @State private var tapScale: CGFloat = 1.0

    var body: some View {
        ZStack {
            // ── 카드 비주얼 배경 (non-interactive) ──
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.white)

            // 하이라이트 테두리
            if isHighlighted {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(Color.blue, lineWidth: 2)
            }

            // 그라데이션 애니메이션 (재생 glow)
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.25, green: 0.45, blue: 1.0).opacity(0.16),
                        Color(red: 0.55, green: 0.2, blue: 0.95).opacity(0.08)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .opacity(breathe ? 0.9 : 0.3)
                .animation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true), value: breathe)

                LinearGradient(
                    colors: [
                        Color(red: 0.55, green: 0.2, blue: 0.95).opacity(0.16),
                        Color(red: 0.25, green: 0.45, blue: 1.0).opacity(0.08)
                    ],
                    startPoint: .topTrailing, endPoint: .bottomLeading
                )
                .opacity(breathe ? 0.3 : 0.9)
                .animation(.easeInOut(duration: 0.35).repeatForever(autoreverses: true), value: breathe)
            }
            .opacity(isGlowing ? 1.0 : 0.0)
            .animation(.easeOut(duration: 0.45), value: isGlowing)

            // ── 인터랙티브 레이어 ──
            VStack(alignment: .leading, spacing: 4) {
                // 일본어 문장 (TTS 버튼이 이 영역 커버)
                Button {
                    TTSManager.shared.speak(sentence.japanese, googleApiKey: store.settings.googleTtsKey)
                    withAnimation(.easeIn(duration: 0.08)) { tapScale = 0.95 }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { tapScale = 1.0 }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        SentenceTextView(
                            text: sentence.japanese,
                            furiganaDict: sentence.furiganaDict,
                            emphasisSet: sentence.emphasisSet
                        )
                        if !sentence.reading.isEmpty {
                            Text(sentence.reading).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // 한국어 의미 + 액션 버튼 (나란히, hit-area 완전 분리)
                HStack(alignment: .center, spacing: 6) {
                    // 의미 텍스트도 TTS 트리거
                    Button {
                        TTSManager.shared.speak(sentence.japanese, googleApiKey: store.settings.googleTtsKey)
                        withAnimation(.easeIn(duration: 0.08)) { tapScale = 0.95 }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { tapScale = 1.0 }
                        }
                    } label: {
                        Text(sentence.meaning)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    // 액션 버튼 (TTS와 독립된 hit-area)
                    HStack(spacing: 0) {
                        Button { onEdit?() } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 15))
                                .foregroundStyle(Color(hex: "dadae2"))
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressScaleStyle())

                        Button {
                            Task { await store.toggleMemorizedSentence(sentence) }
                        } label: {
                            Image(systemName: "star.fill")
                                .font(.system(size: 17))
                                .foregroundStyle(sentence.memorized ? .blue : Color(hex: "dadae2"))
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                }
            }
            .padding(.top, 14)
            .padding(.bottom, 8)
            .padding(.horizontal, 17)
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.01), radius: 8, x: 0, y: 2)
        .scaleEffect(tapScale)
        .onAppear { breathe = true }
        .onChange(of: TTSManager.shared.isPlaying) { _, isPlaying in
            let isMyCard = TTSManager.shared.currentSpeakText == sentence.japanese
            isGlowing = isPlaying && isMyCard
        }
        .onChange(of: TTSManager.shared.currentSpeakText) { _, _ in
            let isMyCard = TTSManager.shared.currentSpeakText == sentence.japanese
            isGlowing = TTSManager.shared.isPlaying && isMyCard
        }
    }
}

// MARK: - 문장 수정 모달

struct EditSentenceView: View {
    let sentence: Sentence

    @EnvironmentObject var store: VocabStore
    @Environment(\.dismiss) var dismiss

    @State private var japanese = ""
    @State private var meaning = ""
    @State private var furiganaMap: [String: String] = [:]
    @State private var emphasisSet: Set<Int> = []

    // 변경 감지
    @State private var prefillDone = false
    @State private var userHasInteracted = false

    @State private var isSaving = false
    @State private var showDeleteConfirm = false
    @FocusState private var focusedField: SentenceEditField?

    // 연속 한자 그룹 목록
    private var kanjiGroups: [String] { extractSentenceKanjiGroups(from: japanese) }

    private var canSave: Bool {
        !japanese.trimmingCharacters(in: .whitespaces).isEmpty &&
        !meaning.trimmingCharacters(in: .whitespaces).isEmpty &&
        userHasInteracted
    }

    private var furiganaJSON: String {
        let filtered = furiganaMap.filter { !$0.value.isEmpty }
        guard !filtered.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: filtered),
              let str  = String(data: data, encoding: .utf8) else { return "" }
        return str
    }

    private var emphasisString: String {
        emphasisSet.filter { $0 < japanese.count }.sorted().map(String.init).joined(separator: ",")
    }

    var body: some View {
        VStack(spacing: 0) {

            // ── 헤더 ──────────────────────────────────────
            ZStack {
                Text("문장 수정")
                    .font(.system(size: 17, weight: .bold))
                HStack {
                    Button("취소") { dismiss() }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .glassEffect(in: Capsule())
                        .buttonStyle(PressScaleStyle())
                    Spacer()
                    if isSaving {
                        ProgressView()
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .glassEffect(in: Capsule())
                    } else {
                        Button("저장") { save() }
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(canSave ? .white : Color(.systemGray3))
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .background { if canSave { Capsule().fill(Color.blue) } }
                            .glassEffect(in: Capsule())
                            .disabled(!canSave)
                            .buttonStyle(PressScaleStyle())
                            .animation(.easeInOut(duration: 0.2), value: canSave)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)

            // ── 폼 ────────────────────────────────────────
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {

                    // 일본어 문장
                    sentFieldLabel("일본어 문장")
                    TextField("", text: $japanese)
                        .focused($focusedField, equals: .japanese)
                        .sentFieldStyle(focused: focusedField == .japanese)
                        .onChange(of: japanese) { _, newVal in
                            if prefillDone { userHasInteracted = true }
                            onJapaneseChanged(newVal)
                        }

                    // 한국어 뜻 + 사전 열기
                    HStack(alignment: .center) {
                        sentFieldLabel("한국어 뜻")
                        Text("*").foregroundStyle(.red).font(.caption)
                        Spacer()
                        Button("사전 열기") {
                            let query = japanese.isEmpty ? meaning : japanese
                            if let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                               let url = URL(string: "https://ja.dict.naver.com/#/search?query=\(encoded)") {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(hex: "2980b9"))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color(hex: "e8f0fb"))
                        .clipShape(Capsule())
                        .buttonStyle(PressScaleStyle())
                    }
                    TextField("", text: $meaning)
                        .focused($focusedField, equals: .meaning)
                        .sentFieldStyle(focused: focusedField == .meaning)
                        .onChange(of: meaning) { _, _ in
                            if prefillDone { userHasInteracted = true }
                        }

                    // ── 후리가나 (한자 그룹 단위) ──────────────
                    if !kanjiGroups.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            sentFieldLabel("후리가나")
                            ForEach(kanjiGroups, id: \.self) { group in
                                HStack(spacing: 10) {
                                    Text(group)
                                        .font(.system(size: group.count > 1 ? 20 : 24, weight: .bold))
                                        .frame(minWidth: 36, alignment: .center)
                                    HStack {
                                        TextField("ふりがな", text: Binding(
                                            get: { furiganaMap[group] ?? "" },
                                            set: {
                                                furiganaMap[group] = $0
                                                userHasInteracted = true
                                            }
                                        ))
                                        .focused($focusedField, equals: .furigana(group))
                                        .autocorrectionDisabled()
                                        .textInputAutocapitalization(.never)
                                        if !(furiganaMap[group] ?? "").isEmpty {
                                            Button {
                                                furiganaMap[group] = ""
                                                userHasInteracted = true
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.system(size: 16))
                                                    .foregroundStyle(Color(.systemGray3))
                                            }.buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, 12).padding(.vertical, 10)
                                    .background(focusedField == .furigana(group) ? Color.white : Color(hex: "f0f1f5"))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10)
                                        .stroke(focusedField == .furigana(group) ? Color.blue : Color.clear, lineWidth: 2))
                                    .animation(.easeInOut(duration: 0.15), value: focusedField == .furigana(group))
                                }
                            }
                        }
                    }

                    // ── 밑줄 강조 (줄바꿈 셀렉터) ──────────────
                    if !japanese.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("클릭해서 강조표시")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if !emphasisSet.isEmpty {
                                    Button("초기화") {
                                        emphasisSet = []
                                        userHasInteracted = true
                                    }
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 12).padding(.vertical, 5)
                                    .background(Color(hex: "e3e4e8"))
                                    .clipShape(Capsule())
                                    .buttonStyle(PressScaleStyle())
                                }
                            }
                            // HFlowLayout으로 줄바꿈, 자간 최소화
                            HFlowLayout(hSpacing: 1, vSpacing: 8) {
                                ForEach(Array(japanese.enumerated()), id: \.offset) { idx, char in
                                    Button {
                                        if emphasisSet.contains(idx) { emphasisSet.remove(idx) }
                                        else { emphasisSet.insert(idx) }
                                        userHasInteracted = true
                                    } label: {
                                        ZStack(alignment: .bottom) {
                                            if emphasisSet.contains(idx) {
                                                Rectangle()
                                                    .fill(Color(hex: "a0fcea"))
                                                    .frame(height: 9)
                                                    .offset(y: -2)
                                            }
                                            Text(String(char))
                                                .font(.system(size: 26, weight: .semibold))
                                                .foregroundStyle(Color.primary)
                                        }
                                        .padding(.horizontal, 1)
                                        .padding(.bottom, 1)
                                    }
                                    .buttonStyle(.plain)
                                    .animation(.spring(response: 0.2, dampingFraction: 0.7), value: emphasisSet.contains(idx))
                                }
                            }
                            .padding(.vertical, 4).padding(.horizontal, 2)
                        }
                        .padding(14)
                        .background(Color(hex: "f0f1f5"))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    // ── 삭제 버튼 ──────────────────────────────
                    HStack {
                        Spacer()
                        Button { showDeleteConfirm = true } label: {
                            Text("문장 삭제")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(PressScaleStyle())
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 36)
            }
        }
        .background(Color.white)
        .onAppear { prefill() }
        .confirmationDialog("문장을 삭제할까요?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("삭제", role: .destructive) {
                Task { await store.deleteSentence(sentence); dismiss() }
            }
        }
    }

    // MARK: - Helpers

    private func prefill() {
        japanese = sentence.japanese
        meaning  = sentence.meaning
        var dict = sentence.furiganaDict
        emphasisSet = sentence.emphasisSet

        // 구버전 개별 한자 키 → 그룹 키로 마이그레이션 (메모리 내)
        let groups = extractSentenceKanjiGroups(from: japanese)
        for group in groups where group.count > 1 {
            if (dict[group] ?? "").isEmpty {
                let combined = group.map { dict[String($0)] ?? "" }.joined()
                if !combined.isEmpty {
                    dict[group] = combined
                    for ch in group { dict.removeValue(forKey: String(ch)) }
                }
            }
        }
        furiganaMap = dict

        Task { @MainActor in prefillDone = true }
    }

    private func onJapaneseChanged(_ newVal: String) {
        let newGroups = extractSentenceKanjiGroups(from: newVal)
        for group in newGroups where furiganaMap[group] == nil {
            furiganaMap[group] = ""
            // prefillDone 이전(편집모달 초기 로드 중)에는 자동완성 호출 안 함
            if prefillDone { fetchFurigana(for: group) }
        }
        let currentSet = Set(newGroups)
        for key in furiganaMap.keys where !currentSet.contains(key) {
            furiganaMap.removeValue(forKey: key)
        }
    }

    private func fetchFurigana(for group: String) {
        Task {
            guard let encoded = group.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://jisho.org/api/v1/search/words?keyword=\(encoded)")
            else { return }
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard let json    = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let dataArr = json["data"] as? [[String: Any]] else { return }
                // 그룹과 정확히 일치하는 항목 우선
                for entry in dataArr {
                    if let japArr = entry["japanese"] as? [[String: Any]] {
                        for jap in japArr {
                            if let word = jap["word"] as? String, word == group,
                               let reading = jap["reading"] as? String {
                                await MainActor.run {
                                    if (furiganaMap[group] ?? "").isEmpty { furiganaMap[group] = reading }
                                }
                                return
                            }
                        }
                    }
                }
                // 첫 번째 항목 fallback (히라가나만 추출)
                if let first = dataArr.first,
                   let japArr = first["japanese"] as? [[String: Any]],
                   let firstJ = japArr.first,
                   let reading = firstJ["reading"] as? String {
                    let hira = String(reading.unicodeScalars.filter { $0.value >= 0x3040 && $0.value <= 0x309F })
                    let result = hira.isEmpty ? reading : hira
                    await MainActor.run {
                        if (furiganaMap[group] ?? "").isEmpty { furiganaMap[group] = result }
                    }
                }
            } catch {}
        }
    }

    private func save() {
        isSaving = true
        var updated = sentence
        updated.japanese = japanese.trimmingCharacters(in: .whitespaces)
        updated.meaning  = meaning.trimmingCharacters(in: .whitespaces)
        updated.furigana = furiganaJSON
        updated.emphasis = emphasisString
        Task { await store.updateSentence(updated); dismiss() }
    }
}

// MARK: - 공유 FocusState 열거형

private enum SentenceEditField: Hashable {
    case japanese, meaning
    case furigana(String)
}

// MARK: - TextField 스타일 헬퍼

private struct SentFieldStyle: ViewModifier {
    var isFocused: Bool = false
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(isFocused ? Color.white : Color(hex: "f0f1f5"))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isFocused ? Color.blue : Color.clear, lineWidth: 2)
            )
            .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}

private extension View {
    func sentFieldStyle(focused: Bool = false) -> some View {
        modifier(SentFieldStyle(isFocused: focused))
    }
}
