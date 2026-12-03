import SwiftUI

// MARK: - Tab Bar State Manager

@MainActor
class TabBarStateManager: ObservableObject {
    @Published var isVisible: Bool = true
    @Published var isQuizActive: Bool = false

    func scrolledDown() {
        guard !isQuizActive else { return }
        withAnimation(.easeInOut(duration: 0.25)) { isVisible = false }
    }

    func scrolledUp() {
        guard !isQuizActive else { return }
        withAnimation(.easeInOut(duration: 0.25)) { isVisible = true }
    }

    func enterQuiz() {
        withAnimation(.easeInOut(duration: 0.2)) { isQuizActive = true }
    }

    func exitQuiz() {
        withAnimation(.easeInOut(duration: 0.2)) {
            isQuizActive = false
            isVisible = true
        }
    }
}

// MARK: - Kanji Icon Helper

private func kanjiTabIcon() -> Image {
    let font = UIFont.systemFont(ofSize: 21, weight: .bold)
    let text = "漢" as NSString
    let attrs: [NSAttributedString.Key: Any] = [.font: font]
    let size = text.size(withAttributes: attrs)
    let renderer = UIGraphicsImageRenderer(size: size)
    let uiImage = renderer.image { _ in
        text.draw(at: .zero, withAttributes: attrs)
    }.withRenderingMode(.alwaysTemplate)
    return Image(uiImage: uiImage)
}

// MARK: - Custom Tab Bar

struct CustomTabBar: View {
    @Binding var selectedTab: Int

    private struct TabItem {
        let label: String
        let icon: String?       // nil = kanji image
    }

    private let items: [TabItem] = [
        TabItem(label: "단어",   icon: "book.fill"),
        TabItem(label: "한자",   icon: nil),
        TabItem(label: "문장",   icon: "text.bubble.fill"),
        TabItem(label: "시험",   icon: "pencil.and.list.clipboard"),
        TabItem(label: "설정",   icon: "gearshape.fill"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<items.count, id: \.self) { idx in
                Button {
                    selectedTab = idx
                } label: {
                    VStack(spacing: 3) {
                        if let name = items[idx].icon {
                            Image(systemName: name)
                                .font(.system(size: 22))
                                .frame(height: 24)
                        } else {
                            kanjiTabIcon()
                                .font(.system(size: 22))
                                .frame(height: 24)
                        }
                        Text(items[idx].label)
                            .font(.system(size: 10))
                    }
                    .foregroundStyle(selectedTab == idx
                        ? Color.accentColor
                        : Color(UIColor.secondaryLabel))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(.bar)
        .overlay(Divider(), alignment: .top)
    }
}

// MARK: - Content View

struct ContentView: View {
    @StateObject private var store = VocabStore()
    @StateObject private var tabBarState = TabBarStateManager()
    @State private var selectedTab = 0
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selectedTab) {
            WordsView().tag(0)
            KanjiView().tag(1)
            SentencesView().tag(2)
            QuizView().tag(3)
            SettingsView().tag(4)
        }
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !tabBarState.isQuizActive {
                CustomTabBar(selectedTab: $selectedTab)
                    .opacity(tabBarState.isVisible ? 1 : 0)
                    .animation(.easeInOut(duration: 0.25), value: tabBarState.isVisible)
            }
        }
        .environmentObject(store)
        .environmentObject(tabBarState)
        .task {
            if store.settings.isConfigured {
                await store.loadData()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active && store.settings.isConfigured {
                Task { await store.loadData() }
            }
        }
    }
}
