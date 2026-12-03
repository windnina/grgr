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
    @FocusState private var searchFocused: Bool

    private let buttonAreaHeight: CGFloat = 60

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
            // japanese 가 히라가나전용일 때 kimp(중요한자 필드)로 보완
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

        return map.values.sorted { $0.id < $1.id }
    }

    var filtered: [WordDerivedKanji] {
        let base = searchText.isEmpty ? allDerivedKanjis : allDerivedKanjis.filter {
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
                    .padding(.top, 2)

                    HStack(spacing: 10) {
                        FilterPill(label: "전체", count: "\(totalKanjiCount)", icon: nil, isSelected: !filterImportant) {
                            filterImportant = false
                        }
                        FilterPill(label: "중요", count: "(\(memorizedKanjiPercent)%)", icon: "star.fill", isSelected: filterImportant) {
                            filterImportant = true
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 4)

                    if showSearch {
                        HStack(spacing: 10) {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                                TextField("한자·읽기·뜻 검색", text: $searchText)
                                    .focused($searchFocused)
                                    .autocorrectionDisabled()
                                    .textInputAutocapitalization(.never)
                                if !searchText.isEmpty {
                                    Button { searchText = "" } label: {
                                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                    }.buttonStyle(PressScaleStyle())
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color(.systemGray6))
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                            Button("취소") {
                                searchText = ""; showSearch = false; searchFocused = false
                            }.foregroundStyle(.blue).buttonStyle(PressScaleStyle())
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                    }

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
                        LazyVStack(spacing: 0) {
                            ForEach(filtered) { kanji in
                                DerivedKanjiRow(kanji: kanji)
                                    .padding(.horizontal, 16)
                                Divider().padding(.leading, 84)
                            }
                        }
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .shadow(color: .black.opacity(0.05), radius: 6, x: 0, y: 2)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 20)
                    }
                }
                .refreshable {
                    await store.loadData()
                }

                // ── 고정 버튼 (우측 상단, 배경 없음) ─────────────
                HStack {
                    Spacer()
                    HStack(spacing: 8) {
                        Button {
                            showSearch.toggle()
                            if showSearch { searchFocused = true }
                            else { searchText = ""; searchFocused = false }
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
                }
                .frame(height: buttonAreaHeight)
                .padding(.top, 4)
            }
            .background(Color(hex: "f2f2f6").ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAdd) { AddKanjiView() }
        }
    }
}

// MARK: - Row

// 단어에서 파생된 한자 행 (read-only 별표)
struct DerivedKanjiRow: View {
    let kanji: WordDerivedKanji

    var body: some View {
        HStack(spacing: 16) {
            Text(kanji.id)
                .font(.system(size: 40, weight: .bold))
                .frame(width: 52, alignment: .center)

            VStack(alignment: .leading, spacing: 3) {
                if !kanji.meaning.isEmpty {
                    Text(kanji.meaning).font(.headline)
                }
            }

            Spacer()

            Image(systemName: kanji.isImportant ? "star.fill" : "star")
                .font(.system(size: 18))
                .foregroundStyle(kanji.isImportant ? .blue : Color.secondary.opacity(0.5))
        }
        .padding(.vertical, 12)
    }
}

// 기존 KanjiRow (AddKanjiView 등 호환용으로 유지)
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
                Image(systemName: kanji.memorized ? "star.fill" : "star")
                    .font(.system(size: 18))
                    .foregroundStyle(kanji.memorized ? .blue : Color.secondary.opacity(0.5))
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
