import SwiftUI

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

// MARK: - Custom Tab Bar (floating liquid glass pill)

struct CustomTabBar: View {
    @Binding var selectedTab: Int

    private struct TabItem { let label: String; let icon: String? }

    private let items: [TabItem] = [
        TabItem(label: "단어", icon: "book.fill"),
        TabItem(label: "한자", icon: nil),
        TabItem(label: "문장", icon: "text.bubble.fill"),
        TabItem(label: "시험", icon: "pencil.and.list.clipboard"),
        TabItem(label: "설정", icon: "gearshape.fill"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<items.count, id: \.self) { idx in
                Button { selectedTab = idx } label: {
                    VStack(spacing: 3) {
                        if let name = items[idx].icon {
                            Image(systemName: name)
                                .font(.system(size: 21))
                                .frame(height: 24)
                        } else {
                            kanjiTabIcon()
                                .font(.system(size: 21))
                                .frame(height: 24)
                        }
                        Text(items[idx].label)
                            .font(.system(size: 10, weight: selectedTab == idx ? .semibold : .regular))
                    }
                    .foregroundStyle(selectedTab == idx ? Color.accentColor : Color(UIColor.secondaryLabel))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .glassEffect(in: RoundedRectangle(cornerRadius: 32))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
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
            // 뷰를 완전히 제거해야 safeAreaInset 공간도 사라짐 (opacity만으론 공간 유지)
            Group {
                if !tabBarState.isQuizActive && tabBarState.isVisible {
                    CustomTabBar(selectedTab: $selectedTab)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: tabBarState.isVisible)
            .animation(.easeInOut(duration: 0.22), value: tabBarState.isQuizActive)
        }
        .environmentObject(store)
        .environmentObject(tabBarState)
        .task {
            if store.settings.isConfigured { await store.loadData() }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active && store.settings.isConfigured {
                Task { await store.loadData() }
            }
        }
    }
}
