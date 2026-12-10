import SwiftUI

// MARK: - AddWordView (단어 추가 / 수정 모달)
struct AddWordView: View {
    var editingWord: Word? = nil

    @EnvironmentObject var store: VocabStore
    @Environment(\.dismiss) var dismiss

    // ── 탭 (추가 모드: 단어=0, 문장=1)
    @State private var selectedTab: Int

    // ── 단어 필드
    @State private var japanese = ""
    @State private var reading = ""
    @State private var meaning = ""
    @State private var notes = ""
    @State private var pron = "k"
    @State private var kanjiMeanings: [String: String] = [:]
    @State private var kanjiImportant: Set<String> = []

    // ── 문장 필드
    @State private var sentJapanese = ""
    @State private var sentMeaning = ""
    @State private var sentFuriganaMap: [String: String] = [:]
    @State private var sentEmphasisSet: Set<Int> = []

    @State private var isSaving = false
    @State private var showDeleteConfirm = false
    @State private var prefillDone = false
    @State private var userHasInteracted = false

    @FocusState private var focusedField: FormField?

    // MARK: - Init

    init(editingWord: Word? = nil, initialTab: Int = 0) {
        self.editingWord = editingWord
        self._selectedTab = State(initialValue: editingWord != nil ? 0 : initialTab)
    }

    // MARK: - Computed

    private var isEditing: Bool { editingWord != nil }

    private var canSaveWord: Bool {
        (!japanese.trimmingCharacters(in: .whitespaces).isEmpty ||
         !reading.trimmingCharacters(in: .whitespaces).isEmpty) &&
        !meaning.trimmingCharacters(in: .whitespaces).isEmpty &&
        (!isEditing || userHasInteracted)
    }
    private var canSaveSentence: Bool {
        !sentJapanese.trimmingCharacters(in: .whitespaces).isEmpty &&
        !sentMeaning.trimmingCharacters(in: .whitespaces).isEmpty
    }
    private var canSave: Bool { selectedTab == 0 ? canSaveWord : canSaveSentence }

    private var kanjiList: [String] { extractKanji(from: japanese) }
    // 문장 후리가나: 연속 한자 그룹 단위
    private var sentKanjiGroups: [String] { extractSentenceKanjiGroups(from: sentJapanese) }

    private var sentFuriganaJSON: String {
        let filtered = sentFuriganaMap.filter { !$0.value.isEmpty }
        guard !filtered.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: filtered),
              let str  = String(data: data, encoding: .utf8) else { return "" }
        return str
    }
    private var sentEmphasisString: String {
        sentEmphasisSet.filter { $0 < sentJapanese.count }
            .sorted().map(String.init).joined(separator: ",")
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 0) {

            // ── 헤더 ──────────────────────────────────────
            ZStack {
                Text(isEditing ? "단어 수정" : "추가")
                    .font(.system(size: 17, weight: .bold))

                HStack {
                    Button("취소") { dismiss() }
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .glassEffect(in: Capsule())
                        .buttonStyle(PressScaleStyle())

                    Spacer()

                    if isSaving {
                        ProgressView()
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .glassEffect(in: Capsule())
                    } else {
                        saveCapsuleButton
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 20)
            .padding(.bottom, 16)

            // ── 탭 (추가 모드만) ──────────────────────────
            if !isEditing {
                Picker("", selection: $selectedTab) {
                    Text("단어").tag(0)
                    Text("문장").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 4)
            }

            // ── 폼 ────────────────────────────────────────
            ScrollView {
                if selectedTab == 0 { wordForm }
                else                { sentenceForm }
            }
        }
        .background(Color.white)
        .onAppear { prefill() }
        .onChange(of: japanese) { _, newVal in
            if prefillDone { userHasInteracted = true }
            syncKanjiMeanings(for: extractKanji(from: newVal))
        }
        .onChange(of: focusedField) { oldField, newField in
            // japanese 필드에서 벗어날 때 히라가나 자동완성 (추가 모드 전용)
            if oldField == .japanese && newField != .japanese
                && !isEditing
                && reading.trimmingCharacters(in: .whitespaces).isEmpty {
                fetchReading(for: japanese)
            }
        }
        .onChange(of: reading)   { _, _ in if prefillDone { userHasInteracted = true } }
        .onChange(of: meaning)   { _, _ in if prefillDone { userHasInteracted = true } }
        .onChange(of: notes)     { _, _ in if prefillDone { userHasInteracted = true } }
        .onChange(of: pron)      { _, _ in if prefillDone { userHasInteracted = true } }
        .onChange(of: sentJapanese) { _, newVal in onSentJapaneseChanged(newVal) }
        .confirmationDialog("단어를 삭제할까요?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("삭제", role: .destructive) {
                if let w = editingWord {
                    Task { await store.deleteWord(w); dismiss() }
                }
            }
        }
    }

    // MARK: - 저장 버튼 (비활성: 글래스 / 활성: 파란 배경 글래스)

    @ViewBuilder
    private var saveCapsuleButton: some View {
        Button("저장") { save() }
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(canSave ? .white : Color(.systemGray3))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background {
                if canSave { Capsule().fill(Color.blue) }
            }
            .glassEffect(in: Capsule())
            .disabled(!canSave)
            .buttonStyle(PressScaleStyle())
            .animation(.easeInOut(duration: 0.2), value: canSave)
    }

    // MARK: - 단어 폼

    @ViewBuilder
    private var wordForm: some View {
        VStack(alignment: .leading, spacing: 18) {

            formField(label: "한자표기") {
                TextField("", text: $japanese)
                    .focused($focusedField, equals: .japanese)
                    .formTextFieldStyle(focused: focusedField == .japanese)
            }

            formField(label: "히라가나") {
                TextField("", text: $reading)
                    .focused($focusedField, equals: .reading)
                    .formTextFieldStyle(focused: focusedField == .reading)
            }

            formField(label: "발음기준") {
                Picker("발음기준", selection: $pron) {
                    Text("한자발음").tag("k")
                    Text("히라가나발음").tag("h")
                }
                .pickerStyle(.segmented)
                .onChange(of: pron) { _, newPron in
                    let text: String
                    if newPron == "h" {
                        text = reading.trimmingCharacters(in: .whitespaces)
                    } else {
                        text = japanese.trimmingCharacters(in: .whitespaces)
                    }
                    if !text.isEmpty {
                        TTSManager.shared.speak(text, googleApiKey: store.settings.googleTtsKey)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center) {
                    Text("한국어 뜻")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("*").foregroundStyle(.red).font(.caption)
                    Spacer()
                    Button("사전 열기") {
                        let q = japanese.isEmpty ? reading : japanese
                        if let url = URL(string: "https://ja.dict.naver.com/#/search?query=\(q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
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
                    .formTextFieldStyle(focused: focusedField == .meaning)
            }

            if !kanjiList.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("한자뜻 (각 한자의 훈음)")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)

                    ForEach(kanjiList, id: \.self) { kanji in
                        HStack(spacing: 10) {
                            Text(kanji).font(.system(size: 22, weight: .bold)).frame(width: 32)
                            TextField("", text: Binding(
                                get: { kanjiMeanings[kanji] ?? "" },
                                set: { kanjiMeanings[kanji] = $0; if prefillDone { userHasInteracted = true } }
                            ))
                            .focused($focusedField, equals: .kanjiMeaning(kanji))
                            .padding(.trailing, (kanjiMeanings[kanji] ?? "").isEmpty ? 0 : 20)
                            .formTextFieldStyle(focused: focusedField == .kanjiMeaning(kanji))
                            .overlay(alignment: .trailing) {
                                if !(kanjiMeanings[kanji] ?? "").isEmpty {
                                    Button {
                                        kanjiMeanings[kanji] = ""
                                        if prefillDone { userHasInteracted = true }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(Color.secondary.opacity(0.5))
                                            .font(.system(size: 16))
                                    }
                                    .buttonStyle(.plain)
                                    .padding(.trailing, 8)
                                }
                            }
                            Button {
                                if kanjiImportant.contains(kanji) { kanjiImportant.remove(kanji) }
                                else { kanjiImportant.insert(kanji) }
                                if prefillDone { userHasInteracted = true }
                            } label: {
                                Image(systemName: kanjiImportant.contains(kanji) ? "star.fill" : "star")
                                    .font(.system(size: 20))
                                    .foregroundStyle(kanjiImportant.contains(kanji) ? .blue : Color.secondary.opacity(0.4))
                            }.buttonStyle(PressScaleStyle())
                        }
                    }
                }
            }

            formField(label: "예문") {
                TextField("", text: $notes, axis: .vertical)
                    .lineLimit(3...5)
                    .focused($focusedField, equals: .notes)
                    .formTextFieldStyle(focused: focusedField == .notes)
            }

            if isEditing {
                HStack {
                    Spacer()
                    Button { showDeleteConfirm = true } label: {
                        Text("단어 삭제")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(PressScaleStyle())
                }
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 32)
    }

    // MARK: - 문장 폼

    @ViewBuilder
    private var sentenceForm: some View {
        VStack(alignment: .leading, spacing: 18) {

            // 일본어 문장 (단일행)
            VStack(alignment: .leading, spacing: 6) {
                Text("일본어 문장")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("", text: $sentJapanese)
                    .focused($focusedField, equals: .sentJapanese)
                    .formTextFieldStyle(focused: focusedField == .sentJapanese)
            }

            // 한국어 뜻 (단일행) + 사전 열기
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center) {
                    Text("한국어 뜻")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("*").foregroundStyle(.red).font(.caption)
                    Spacer()
                    Button("사전 열기") {
                        let q = sentJapanese.isEmpty ? sentMeaning : sentJapanese
                        if let url = URL(string: "https://ja.dict.naver.com/#/search?query=\(q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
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
                TextField("", text: $sentMeaning)
                    .focused($focusedField, equals: .sentMeaning)
                    .formTextFieldStyle(focused: focusedField == .sentMeaning)
            }

            // ── 후리가나 (한자 그룹 단위로 표시) ───────────
            if !sentKanjiGroups.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("후리가나")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    ForEach(sentKanjiGroups, id: \.self) { group in
                        HStack(spacing: 10) {
                            Text(group)
                                .font(.system(size: group.count > 1 ? 20 : 24, weight: .bold))
                                .frame(minWidth: 36, alignment: .center)
                            HStack {
                                TextField("ふりがな", text: Binding(
                                    get: { sentFuriganaMap[group] ?? "" },
                                    set: { sentFuriganaMap[group] = $0 }
                                ))
                                .focused($focusedField, equals: .sentFurigana(group))
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                if !(sentFuriganaMap[group] ?? "").isEmpty {
                                    Button { sentFuriganaMap[group] = "" } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(Color(.systemGray3))
                                    }.buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .background(focusedField == .sentFurigana(group) ? Color.white : Color(hex: "f0f1f5"))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(focusedField == .sentFurigana(group) ? Color.blue : Color.clear, lineWidth: 2))
                            .animation(.easeInOut(duration: 0.15), value: focusedField == .sentFurigana(group))
                        }
                    }
                }
            }

            // ── 밑줄 강조 (줄바꿈 셀렉터, 자간 최소화) ────
            if !sentJapanese.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("클릭해서 강조표시")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if !sentEmphasisSet.isEmpty {
                            Button("초기화") { sentEmphasisSet = [] }
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12).padding(.vertical, 5)
                                .background(Color(hex: "e3e4e8"))
                                .clipShape(Capsule())
                                .buttonStyle(PressScaleStyle())
                        }
                    }
                    HFlowLayout(hSpacing: 1, vSpacing: 8) {
                        ForEach(Array(sentJapanese.enumerated()), id: \.offset) { idx, char in
                            Button {
                                if sentEmphasisSet.contains(idx) { sentEmphasisSet.remove(idx) }
                                else { sentEmphasisSet.insert(idx) }
                            } label: {
                                ZStack(alignment: .bottom) {
                                    if sentEmphasisSet.contains(idx) {
                                        Rectangle()
                                            .fill(Color(hex: "2BBEF9"))
                                            .frame(height: 8)
                                    }
                                    Text(String(char))
                                        .font(.system(size: 26, weight: .semibold))
                                        .foregroundStyle(Color.primary)
                                }
                                .padding(.horizontal, 1)
                                .padding(.bottom, 1)
                            }
                            .buttonStyle(.plain)
                            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: sentEmphasisSet.contains(idx))
                        }
                    }
                    .padding(.vertical, 4).padding(.horizontal, 2)
                }
                .padding(14)
                .background(Color(hex: "f0f1f5"))
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 32)
    }

    // MARK: - 헬퍼

    @ViewBuilder
    private func formField<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func extractKanji(from text: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for ch in text {
            let s = String(ch)
            let v = ch.unicodeScalars.first!.value
            if v >= 0x4E00 && v <= 0x9FFF && !seen.contains(s) {
                seen.insert(s); result.append(s)
            }
        }
        return result
    }

    private func syncKanjiMeanings(for list: [String]) {
        for k in list where kanjiMeanings[k] == nil {
            // 1순위: 번들 훈음 사전 조회
            if let bundled = KanjiHuneum.lookup(k) {
                kanjiMeanings[k] = bundled
            // 2순위: 사용자가 직접 등록한 한자 목록
            } else if let localKanji = store.kanjis.first(where: { $0.character == k }),
                      !localKanji.meaning.isEmpty {
                kanjiMeanings[k] = localKanji.meaning
            } else {
                kanjiMeanings[k] = ""
            }
        }
    }

    private func onSentJapaneseChanged(_ newVal: String) {
        // 연속 한자 그룹 단위로 처리
        let newGroups = extractSentenceKanjiGroups(from: newVal)
        for group in newGroups where sentFuriganaMap[group] == nil {
            sentFuriganaMap[group] = ""
            fetchSentFurigana(for: group)
        }
        let currentSet = Set(newGroups)
        for key in sentFuriganaMap.keys where !currentSet.contains(key) {
            sentFuriganaMap.removeValue(forKey: key)
        }
    }

    private func fetchSentFurigana(for group: String) {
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
                                    if (sentFuriganaMap[group] ?? "").isEmpty { sentFuriganaMap[group] = reading }
                                }
                                return
                            }
                        }
                    }
                }
                // fallback: 첫 번째 항목 히라가나 추출
                if let first = dataArr.first,
                   let japArr = first["japanese"] as? [[String: Any]],
                   let firstJ = japArr.first,
                   let reading = firstJ["reading"] as? String {
                    let hira = String(reading.unicodeScalars.filter { $0.value >= 0x3040 && $0.value <= 0x309F })
                    let result = hira.isEmpty ? reading : hira
                    await MainActor.run {
                        if (sentFuriganaMap[group] ?? "").isEmpty { sentFuriganaMap[group] = result }
                    }
                }
            } catch {}
        }
    }

    // MARK: - 단어 히라가나 자동완성 (추가 모드 전용)
    private func fetchReading(for word: String) {
        let trimmed = word.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        // 한자가 포함된 경우에만 API 호출
        let hasKanji = trimmed.unicodeScalars.contains {
            ($0.value >= 0x4E00 && $0.value <= 0x9FFF) ||
            ($0.value >= 0x3400 && $0.value <= 0x4DBF)
        }
        guard hasKanji else { return }
        Task {
            guard let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://jisho.org/api/v1/search/words?keyword=\(encoded)")
            else { return }
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard let json    = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let dataArr = json["data"] as? [[String: Any]] else { return }
                // 입력 단어와 정확히 일치하는 항목 우선
                for entry in dataArr {
                    if let japArr = entry["japanese"] as? [[String: Any]] {
                        for jap in japArr {
                            if let w = jap["word"] as? String, w == trimmed,
                               let r = jap["reading"] as? String {
                                await MainActor.run {
                                    if reading.trimmingCharacters(in: .whitespaces).isEmpty {
                                        reading = r
                                    }
                                }
                                return
                            }
                        }
                    }
                }
                // fallback: 첫 번째 항목 히라가나만 추출
                if let first = dataArr.first,
                   let japArr = first["japanese"] as? [[String: Any]],
                   let firstJ = japArr.first,
                   let r = firstJ["reading"] as? String {
                    let hira = String(r.unicodeScalars.filter { $0.value >= 0x3040 && $0.value <= 0x309F })
                    let result = hira.isEmpty ? r : hira
                    await MainActor.run {
                        if reading.trimmingCharacters(in: .whitespaces).isEmpty {
                            reading = result
                        }
                    }
                }
            } catch {}
        }
    }

    private func prefill() {
        guard let w = editingWord else { return }
        japanese = w.japanese
        reading  = w.reading
        meaning  = w.meaning
        notes    = w.notes
        pron     = w.pron.isEmpty ? "k" : w.pron

        let kanjis = extractKanji(from: w.japanese)
        if !w.km.isEmpty && w.km != w.meaning {
            let parts = w.km.split(separator: ",", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            for (i, kanji) in kanjis.enumerated() {
                kanjiMeanings[kanji] = i < parts.count ? parts[i] : ""
            }
        }
        let impKanjis = w.kimp.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        kanjiImportant = Set(impKanjis.filter { !$0.isEmpty })
        Task { @MainActor in self.prefillDone = true }
    }

    private func buildKmString() -> String {
        kanjiList.map { kanjiMeanings[$0] ?? "" }.joined(separator: ",")
    }
    private func buildKimpString() -> String {
        kanjiList.filter { kanjiImportant.contains($0) }.joined(separator: ",")
    }

    private func save() {
        isSaving = true
        if selectedTab == 0 { saveWord() }
        else                 { saveSentence() }
    }

    private func saveWord() {
        let w = Word(
            id: editingWord?.id ?? UUID().uuidString,
            japanese: japanese.trimmed,
            reading:  reading.trimmed,
            meaning:  meaning.trimmed,
            notes:    notes.trimmed,
            memorized: editingWord?.memorized ?? false,
            km:   buildKmString(),
            kimp: buildKimpString(),
            pron: pron
        )
        Task {
            if isEditing { await store.updateWord(w) }
            else         { await store.addWord(w) }
            dismiss()
        }
    }

    private func saveSentence() {
        let s = Sentence(
            japanese: sentJapanese.trimmed,
            meaning:  sentMeaning.trimmed,
            furigana: sentFuriganaJSON,
            emphasis: sentEmphasisString
        )
        Task { await store.addSentence(s); dismiss() }
    }
}

// MARK: - FocusState 열거형

private enum FormField: Hashable {
    case japanese, reading, meaning, notes
    case kanjiMeaning(String)
    case sentJapanese, sentMeaning
    case sentFurigana(String)
}

// MARK: - TextField 스타일 헬퍼

private struct FormTextFieldStyle: ViewModifier {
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
    }
}

extension View {
    fileprivate func formTextFieldStyle(focused: Bool = false) -> some View {
        modifier(FormTextFieldStyle(isFocused: focused))
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespaces) }
}
