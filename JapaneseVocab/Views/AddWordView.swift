import SwiftUI

struct AddWordView: View {
    @EnvironmentObject var store: VocabStore
    @Environment(\.dismiss) var dismiss

    @State private var japanese = ""
    @State private var reading = ""
    @State private var meaning = ""
    @State private var example = ""
    @State private var isSaving = false

    private var canSave: Bool {
        !japanese.trimmingCharacters(in: .whitespaces).isEmpty &&
        !meaning.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("단어 정보") {
                    TextField("일본어 (예: 食べる)", text: $japanese)
                    TextField("읽기 (예: たべる)", text: $reading)
                    TextField("뜻 (예: 먹다)", text: $meaning)
                }
                Section {
                    TextField("예문 (선택)", text: $example, axis: .vertical)
                        .lineLimit(3...5)
                } header: {
                    Text("예문")
                } footer: {
                    Text("선택 사항입니다")
                }
            }
            .navigationTitle("단어 추가")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("저장") { save() }
                            .disabled(!canSave)
                    }
                }
            }
        }
    }

    private func save() {
        isSaving = true
        let word = Word(
            japanese: japanese.trimmed,
            reading: reading.trimmed,
            meaning: meaning.trimmed,
            examples: example.trimmed.isEmpty ? [] : [example.trimmed]
        )
        Task {
            await store.addWord(word)
            dismiss()
        }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespaces) }
}
