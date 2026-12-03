import SwiftUI

struct QuizView: View {
    @EnvironmentObject var store: VocabStore

    enum QuizMode: String, CaseIterable {
        case words    = "단어"
        case kanji    = "한자"
        case sentences = "문장"
    }

    struct Card: Identifiable {
        let id = UUID()
        let front: String
        let hint: String
        let back: String
    }

    @State private var mode: QuizMode = .words
    @State private var deck: [Card] = []
    @State private var index = 0
    @State private var revealed = false

    private var current: Card? {
        guard index < deck.count else { return nil }
        return deck[index]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Mode picker
                Picker("모드", selection: $mode) {
                    ForEach(QuizMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding()
                .onChange(of: mode) { _, _ in shuffle() }

                if deck.isEmpty {
                    ContentUnavailableView(
                        "\(mode.rawValue)가 없어요",
                        systemImage: "questionmark.circle",
                        description: Text("먼저 \(mode.rawValue) 탭에서 항목을 추가하세요")
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if index >= deck.count {
                    finishedView
                } else if let card = current {
                    cardView(card)
                }
            }
            .navigationTitle("시험")
            .onAppear { if deck.isEmpty { shuffle() } }
        }
    }

    // MARK: - Card view

    @ViewBuilder
    private func cardView(_ card: Card) -> some View {
        VStack(spacing: 20) {
            // Progress bar
            VStack(spacing: 6) {
                ProgressView(value: Double(index), total: Double(deck.count))
                HStack {
                    Text("\(index + 1) / \(deck.count)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(.horizontal)

            Spacer()

            // Flash card
            VStack(spacing: 20) {
                Text(card.front)
                    .font(.system(size: 52, weight: .bold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)

                if !card.hint.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(card.hint)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }

                if revealed {
                    Divider().padding(.horizontal, 20)

                    Text(card.back)
                        .font(.title2.weight(.medium))
                        .multilineTextAlignment(.center)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .padding(32)
            .frame(maxWidth: .infinity)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
            .padding(.horizontal, 20)
            .animation(.spring(duration: 0.3), value: revealed)

            Spacer()

            // Action buttons
            Group {
                if !revealed {
                    Button {
                        withAnimation { revealed = true }
                    } label: {
                        Text("정답 보기")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(.blue)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                } else {
                    Button {
                        revealed = false
                        index += 1
                    } label: {
                        Label("다음", systemImage: "arrow.right")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(.blue)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .padding(.horizontal, 40)
            .padding(.bottom, 20)
        }
    }

    // MARK: - Finished view

    private var finishedView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 72))
                .foregroundStyle(.yellow)

            Text("완료!")
                .font(.largeTitle.bold())

            Text("\(deck.count)개 전부 풀었어요")
                .font(.title3)
                .foregroundStyle(.secondary)

            Button {
                shuffle()
            } label: {
                Label("다시 시작", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .padding()
                    .frame(maxWidth: .infinity)
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 60)
            Spacer()
        }
    }

    // MARK: - Helpers

    private func shuffle() {
        let cards: [Card]
        switch mode {
        case .words:
            cards = store.words.map {
                Card(front: $0.japanese, hint: $0.reading, back: $0.meaning)
            }
        case .kanji:
            cards = store.kanjis.map {
                let reading = [$0.onyomi, $0.kunyomi].filter { !$0.isEmpty }.joined(separator: " / ")
                return Card(front: $0.character, hint: reading, back: $0.meaning)
            }
        case .sentences:
            cards = store.sentences.map {
                Card(front: $0.japanese, hint: $0.reading, back: $0.meaning)
            }
        }
        deck = cards.shuffled()
        index = 0
        revealed = false
    }
}
