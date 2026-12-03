import SwiftUI

struct SentencesView: View {
    @EnvironmentObject var store: VocabStore
    @State private var showAdd = false
    @State private var searchText = ""

    var filtered: [Sentence] {
        guard !searchText.isEmpty else { return store.sentences }
        return store.sentences.filter {
            $0.japanese.contains(searchText) ||
            $0.reading.contains(searchText) ||
            $0.meaning.contains(searchText)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.isLoading {
                    ProgressView("불러오는 중…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if filtered.isEmpty {
                    ContentUnavailableView(
                        "문장이 없어요",
                        systemImage: "text.bubble",
                        description: Text("+ 버튼으로 문장을 추가하세요")
                    )
                } else {
                    List {
                        ForEach(filtered) { sentence in
                            SentenceRow(sentence: sentence)
                        }
                        .onDelete { offsets in
                            let items = offsets.map { filtered[$0] }
                            Task {
                                for item in items { await store.deleteSentence(item) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("문장")
            .searchable(text: $searchText, prompt: "일본어·읽기·뜻 검색")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddSentenceView()
            }
        }
    }
}

// MARK: - Row

struct SentenceRow: View {
    let sentence: Sentence

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(sentence.japanese)
                .font(.body)
            if !sentence.reading.isEmpty {
                Text(sentence.reading)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(sentence.meaning)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Add Sheet

struct AddSentenceView: View {
    @EnvironmentObject var store: VocabStore
    @Environment(\.dismiss) var dismiss

    @State private var japanese = ""
    @State private var reading = ""
    @State private var meaning = ""
    @State private var isSaving = false

    private var canSave: Bool {
        !japanese.trimmingCharacters(in: .whitespaces).isEmpty &&
        !meaning.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("문장") {
                    TextField("일본어 문장", text: $japanese, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("읽기 — ふりがな (선택)", text: $reading, axis: .vertical)
                        .lineLimit(2...4)
                    TextField("뜻 (한국어)", text: $meaning, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle("문장 추가")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("저장") { save() }.disabled(!canSave)
                    }
                }
            }
        }
    }

    private func save() {
        isSaving = true
        let sentence = Sentence(
            japanese: japanese.trimmingCharacters(in: .whitespaces),
            reading: reading.trimmingCharacters(in: .whitespaces),
            meaning: meaning.trimmingCharacters(in: .whitespaces)
        )
        Task {
            await store.addSentence(sentence)
            dismiss()
        }
    }
}
