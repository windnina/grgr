import SwiftUI

// 단어들의 km 필드에서 파생된 한자 표시용 모델
struct WordDerivedKanji: Identifiable {
    let id: String       // 한자 문자 자체
    var meaning: String  // 훈음
    var isImportant: Bool
}

struct KanjiView: View {
    @EnvironmentObject var store: VocabStore
    @State private var showAdd = false
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var filterImportant = false
    @State private var expandedKanji: String? = nil
    @FocusState private var searchFocused: Bool

    // ── 소팅 ──────────────────────────────────────────
    @State private var sortOrder: WordSortOrder = .registered
    @State private var shuffledKanjis: [WordDerivedKanji] = []

    private let buttonAreaHeight: CGFloat = 44

    private func extractKanjiChars(from text: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for ch in text {
            let s = String(ch)
            let scalar = ch.unicodeScalars.first!.value
            if scalar >= 0x4E00 && scalar <= 0x9FFF && !seen.contains(s) {
                seen.insert(s)
                result.append(s)
            }
        }
        return result
    }

    // 한자 목록: kanji.json 별도 등록 + 단어(japanese/kimp)에서 파생
    var allDerivedKanjis: [WordDerivedKanji] {
        var map: [String: WordDerivedKanji] = [:]

        // 1) kanji.json 별도 등록 한자 (우선순위 높음)
        for kanji in store.kanjis {
            let ch = kanji.character.trimmingCharacters(in: .whitespaces)
            guard !ch.isEmpty else { continue }
            map[ch] = WordDerivedKanji(id: ch, meaning: kanji.meaning, isImportant: kanji.memorized)
        }

        // 2) 단어에서 파생 — japanese 한자 추출 + kimp 명시 한자 보완
        for word in store.words {
            var chars = extractKanjiChars(from: word.japanese)
            let kimpChars = word.kimp.split(separator: ",")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            for ch in kimpChars where !chars.contains(ch) { chars.append(ch) }
            guard !chars.isEmpty else { continue }

            let meanings = word.km.isEmpty ? [] :
                word.km.split(separator: ",", omittingEmptySubsequences: false)
                    .map { String($0).trimmingCharacters(in: .whitespaces) }
            let impSet = Set(kimpChars)

            for (i, ch) in chars.enumerated() {
                let meaning = i < meanings.count ? meanings[i] : ""
                if var existing = map[ch] {
                    if existing.meaning.isEmpty && !meaning.isEmpty { existing.meaning = meaning }
                    if impSet.contains(ch) { existing.isImportant = true }
                    map[ch] = existing
                } else {
                    map[ch] = WordDerivedKanji(id: ch, meaning: meaning, isImportant: impSet.contains(ch))
                }
            }
        }

        // 훈음 없는 한자 제외
        return map.values
            .filter { !$0.meaning.isEmpty }
            .sorted { $0.id < $1.id }
    }

    var sortedKanjis: [WordDerivedKanji] {
        switch sortOrder {
        case .registered: return allDerivedKanjis
        case .random:
            // 순서는 셔플 배열 기준, 실제 데이터는 allDerivedKanjis에서 (중요표시 변경 즉시 반영)
            let freshMap = Dictionary(uniqueKeysWithValues: allDerivedKanjis.map { ($0.id, $0) })
            return shuffledKanjis.compactMap { freshMap[$0.id] }
        }
    }

    var filtered: [WordDerivedKanji] {
        let base = searchText.isEmpty ? sortedKanjis : sortedKanjis.filter {
            $0.id.contains(searchText) || $0.meaning.contains(searchText)
        }
        return filterImportant ? base.filter { $0.isImportant } : base
    }

    private var totalKanjiCount: Int { allDerivedKanjis.count }
    private var importantCount: Int { allDerivedKanjis.filter { $0.isImportant }.count }
    private var memorizedKanjiPercent: Int {
        guard totalKanjiCount > 0 else { return 0 }
        return Int(Double(importantCount) / Double(totalKanjiCount) * 100)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {

                // ── 스크롤 콘텐츠 ──────────────────────────────
                ScrollView {

                    HStack {
                        Text("한자").font(.system(size: 34, weight: .bold))
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, UIDevice.current.userInterfaceIdiom == .pad ? 16 : 6)

                    HStack(spacing: 10) {
                        FilterPill(label: "전체", count: "\(totalKanjiCount)", icon: nil, isSelected: !filterImportant) {
                            filterImportant = false
                        }
                        FilterPill(label: "중요", count: "\(importantCount)", icon: nil, isSelected: filterImportant) {
                            filterImportant = true
                        }
                        Spacer()
                        // 소팅 토글 버튼 (오른쪽 끝)
                        Button {
                            if sortOrder == .random {
                                sortOrder = .registered
                            } else {
                                shuffledKanjis = allDerivedKanjis.shuffled()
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
                                ? (filterImportant ? "중요 한자가 없어요" : "한자가 없어요")
                                : "검색 결과 없음",
                            systemImage: "character",
                            description: Text(searchText.isEmpty
                                ? (filterImportant ? "단어에 중요 한자를 표시하세요" : "단어를 등록하면 한자가 자동으로 표시됩니다")
                                : "다른 키워드로 검색해보세요")
                        )
                        .padding(.top, 40)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filtered) { kanji in
                                KanjiCard(
                                    kanji: kanji,
                                    isExpanded: expandedKanji == kanji.id,
                                    onTap: {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                            expandedKanji = expandedKanji == kanji.id ? nil : kanji.id
                                        }
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 20)
                    }
                }

                .refreshable {
                    await store.loadData()
                    if sortOrder == .random { shuffledKanjis = allDerivedKanjis.shuffled() }
                }

                // ── 고정 버튼 (우측 상단) — 검색 시 가로로 펼쳐짐 ─────────────
                HStack(spacing: 0) {
                    if showSearch {
                        HStack(spacing: 10) {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 15))
                                    .foregroundStyle(.secondary)
                                TextField("한자·훈음 검색", text: $searchText)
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
            .sheet(isPresented: $showAdd) { AddKanjiView() }
        }
    }
}

// MARK: - KanjiCard

struct KanjiCard: View {
    let kanji: WordDerivedKanji
    let isExpanded: Bool
    let onTap: () -> Void
    @EnvironmentObject var store: VocabStore
    @State private var isPressed = false

    // 이 한자가 포함된 단어 목록
    var relatedWords: [Word] {
        store.words.filter { $0.japanese.contains(kanji.id) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // ── 한자 메인 행 ──
            HStack(spacing: 0) {
                // 텍스트 영역 탭 → 펼침/닫힘
                Button(action: onTap) {
                    HStack(spacing: 10) {
                        Text(kanji.id)
                            .font(.system(size: 40, weight: .bold))
                            .foregroundStyle(.primary)
                            .frame(width: 44, alignment: .center)
                        Text(kanji.meaning)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.leading, 17)
                    .padding(.vertical, 13)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // 우측: 아래 화살표(펼침) + 별(중요표시)
                HStack(spacing: 0) {
                    // 아래 화살표 — 탭하면 펼침/닫힘
                    Button(action: onTap) {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(hex: "dadae2"))
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleStyle())

                    // 별 — 중요 토글
                    Button {
                        Task { await store.toggleKanjiCharImportant(kanji.id) }
                    } label: {
                        Image(systemName: "star.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(kanji.isImportant ? Color.blue : Color(hex: "dadae2"))
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressScaleStyle())
                }
                .padding(.trailing, 4)
            }

            // ── 관련 단어 (펼침) ──
            if isExpanded && !relatedWords.isEmpty {
                Divider()
                    .padding(.leading, 17)
                    .padding(.trailing, 14)

                VStack(spacing: 0) {
                    ForEach(relatedWords) { word in
                        Button {
                            TTSManager.shared.speak(word.ttsText, googleApiKey: store.settings.googleTtsKey)
                        } label: {
                            HStack(spacing: 6) {
                                Text(word.japanese)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.primary)
                                if !word.reading.isEmpty {
                                    Text(word.reading)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                Text(word.meaning)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.leading, 17)
                            .padding(.trailing, 14)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(PressScaleStyle())

                        if word.id != relatedWords.last?.id {
                            Divider().padding(.horizontal, 17)
                        }
                    }
                }
                .padding(.bottom, 8)
            }
        }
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

// MARK: - 기존 KanjiRow (AddKanjiView 호환용)

struct KanjiRow: View {
    let kanji: Kanji
    @EnvironmentObject var store: VocabStore

    var body: some View {
        HStack(spacing: 16) {
            Text(kanji.character)
                .font(.system(size: 40, weight: .bold))
                .frame(width: 52, alignment: .center)

            VStack(alignment: .leading, spacing: 3) {
                Text(kanji.meaning).font(.headline)
                HStack(spacing: 8) {
                    if !kanji.onyomi.isEmpty {
                        Text(kanji.onyomi).font(.caption).foregroundStyle(.secondary)
                    }
                    if !kanji.kunyomi.isEmpty {
                        Text(kanji.kunyomi).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            Button {
                Task { await store.toggleMemorizedKanji(kanji) }
            } label: {
                Image(systemName: "star.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(kanji.memorized ? .blue : Color.secondary)
            }
            .buttonStyle(PressScaleStyle())
        }
        .padding(.vertical, 12)
    }
}

// MARK: - Add Sheet

struct AddKanjiView: View {
    @EnvironmentObject var store: VocabStore
    @Environment(\.dismiss) var dismiss

    @State private var character = ""
    @State private var onyomi = ""
    @State private var kunyomi = ""
    @State private var meaning = ""
    @State private var isSaving = false

    private var canSave: Bool {
        !character.trimmingCharacters(in: .whitespaces).isEmpty &&
        !meaning.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("한자") {
                    TextField("한자 (예: 食)", text: $character).font(.title2)
                    TextField("뜻 (예: 먹다, 음식)", text: $meaning)
                }
                Section("읽기") {
                    TextField("음독 — 音読み (예: ショク)", text: $onyomi)
                    TextField("훈독 — 訓読み (예: た.べる)", text: $kunyomi)
                }
            }
            .navigationTitle("한자 추가")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving { ProgressView() }
                    else { Button("저장") { save() }.disabled(!canSave) }
                }
            }
        }
    }

    private func save() {
        isSaving = true
        let kanji = Kanji(
            character: character.trimmingCharacters(in: .whitespaces),
            onyomi: onyomi.trimmingCharacters(in: .whitespaces),
            kunyomi: kunyomi.trimmingCharacters(in: .whitespaces),
            meaning: meaning.trimmingCharacters(in: .whitespaces)
        )
        Task { await store.addKanji(kanji); dismiss() }
    }
}
