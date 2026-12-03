import SwiftUI

// "漢" 텍스트를 탭바 아이콘용 template UIImage로 변환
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

struct ContentView: View {
    @StateObject private var store = VocabStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            WordsView()
                .tabItem { Label("단어", systemImage: "book.fill") }
            KanjiView()
                .tabItem { kanjiTabIcon(); Text("한자") }
            SentencesView()
                .tabItem { Label("문장", systemImage: "text.bubble.fill") }
            QuizView()
                .tabItem { Label("시험", systemImage: "pencil.and.list.clipboard") }
            SettingsView()
                .tabItem { Label("설정", systemImage: "gearshape.fill") }
        }
        .environmentObject(store)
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
