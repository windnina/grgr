import SwiftUI

struct ContentView: View {
    @StateObject private var store = VocabStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            WordsView()
                .tabItem { Label("단어", systemImage: "book.fill") }

            KanjiView()
                .tabItem { Label("한자", systemImage: "character") }

            SentencesView()
                .tabItem { Label("문장", systemImage: "text.bubble.fill") }

            QuizView()
                .tabItem { Label("시험", systemImage: "pencil.and.list.clipboard") }

            SettingsView()
                .tabItem { Label("설정", systemImage: "gearshape.fill") }
        }
        .environmentObject(store)
        .task {
            if store.settings.isConfigured {
                await store.loadData()
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active && store.settings.isConfigured {
                Task { await store.loadData() }
            }
        }
    }
}

