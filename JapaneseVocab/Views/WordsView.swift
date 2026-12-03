import SwiftUI

struct WordsView: View {
    @EnvironmentObject var store: VocabStore
    @State private var showAdd = false
    @State private var searchText = ""

    var filtered: [Word] {
        guard !searchText.isEmpty else { return store.words }
        return store.words.filter {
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
                        searchText.isEmpty ? "단어가 없어요" : "검색 결과 없음",
                        systemImage: "book",
                        description: Text(searchText.isEmpty
                            ? "+ 버튼으로 단어를 추가하세요"
                            : "다른 키워드로 검색해보세요")
                    )
                } else {
                    List {
                        ForEach(filtered) { word in
                            WordRow(word: word)
                        }
                        .onDelete { offsets in
                            Task { await store.deleteWords(offsets: offsets, in: filtered) }
                        }
                    }
                }
            }
            .navigationTitle("단어")
            .searchable(text: $searchText, prompt: "일본어·읽기·뜻 검색")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await store.loadData() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAdd) {
                AddWordView()
            }
            .alert("오류", isPresented: .constant(store.errorMessage != nil)) {
                Button("확인") { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }
}

// MARK: - Row

struct WordRow: View {
    let word: Word

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.japanese)
                    .font(.title3.weight(.semibold))
                Text(word.reading)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(word.meaning)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let example = word.examples.first, !example.isEmpty {
                Text(example)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}
