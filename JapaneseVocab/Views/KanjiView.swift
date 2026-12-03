import SwiftUI

struct KanjiView: View {
    @EnvironmentObject var store: VocabStore
    @State private var showAdd = false
    @State private var searchText = ""

    var filtered: [Kanji] {
        guard !searchText.isEmpty else { return store.kanjis }
        return store.kanjis.filter {
            $0.character.contains(searchText) ||
            $0.onyomi.contains(searchText) ||
            $0.kunyomi.contains(searchText) ||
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
                        "한자가 없어요",
                        systemImage: "character",
                        description: Text("+ 버튼으로 한자를 추가하세요")
                    )
                } else {
                    List {
                        ForEach(filtered) { kanji in
                            KanjiRow(kanji: kanji)
                        }
                        .onDelete { offsets in
                            let items = offsets.map { filtered[$0] }
                            Task {
                                for item in items { await store.deleteKanji(item) }
                            }
                        }
                    }
                }
            }
            .navigationTitle("한자")
            .searchable(text: $searchText, prompt: "한자·읽기·뜻 검색")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddKanjiView()
            }
        }
    }
}

// MARK: - Row

struct KanjiRow: View {
    let kanji: Kanji

    var body: some View {
        HStack(spacing: 16) {
            Text(kanji.character)
                .font(.system(size: 40, weight: .bold))
                .frame(width: 52, alignment: .center)

            VStack(alignment: .leading, spacing: 3) {
                Text(kanji.meaning)
                    .font(.headline)

                HStack(spacing: 8) {
                    if !kanji.onyomi.isEmpty {
                        Label(kanji.onyomi, systemImage: "")
                            .labelStyle(.titleOnly)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !kanji.kunyomi.isEmpty {
                        Text(kanji.kunyomi)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.vertical, 4)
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
                    TextField("한자 (예: 食)", text: $character)
                        .font(.title2)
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
        let kanji = Kanji(
            character: character.trimmingCharacters(in: .whitespaces),
            onyomi: onyomi.trimmingCharacters(in: .whitespaces),
            kunyomi: kunyomi.trimmingCharacters(in: .whitespaces),
            meaning: meaning.trimmingCharacters(in: .whitespaces)
        )
        Task {
            await store.addKanji(kanji)
            dismiss()
        }
    }
}
