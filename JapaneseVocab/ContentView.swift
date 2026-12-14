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
    @State private var selectedTab = 0
    // cold launch 시 로드 전에 딥링크가 도착하면 여기에 보관
    @State private var pendingHighlightId: String? = nil
    @State private var pendingHighlightSentenceId: String? = nil

    var body: some View {
        TabView(selection: $selectedTab) {
            WordsView()
                .tabItem { Label("단어", systemImage: "book.fill") }
                .tag(0)
            KanjiView()
                .tabItem { kanjiTabIcon(); Text("한자") }
                .tag(1)
            SentencesView()
                .tabItem { Label("문장", systemImage: "text.bubble.fill") }
                .tag(2)
            QuizView()
                .tabItem { Label("시험", systemImage: "pencil.and.list.clipboard") }
                .tag(3)
            SettingsView()
                .tabItem { Label("설정", systemImage: "gearshape.fill") }
                .tag(4)
        }
        .environmentObject(store)
        .task {
            if store.settings.isConfigured { await store.loadData() }
            await NotificationManager.shared.checkStatus()
            WidgetDataWriter.write(words: store.words)
            WidgetDataWriter.writeSentences(store.sentences)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active && store.settings.isConfigured {
                Task { await store.loadData() }
                // 앱 포그라운드 복귀 시 위젯 데이터 리셔플 (단어가 바뀌도록)
                WidgetDataWriter.write(words: store.words)
                WidgetDataWriter.writeSentences(store.sentences)
            }
        }
        // 단어 로드 완료 시: 위젯 갱신 + 알림 재예약 + pending 딥링크 처리
        .onChange(of: store.words.count) { _, _ in
            WidgetDataWriter.write(words: store.words)
            if store.settings.notificationsEnabled {
                NotificationManager.shared.schedule(
                    words: store.words.filter { $0.memorized },
                    intervalMinutes: store.settings.notificationIntervalMinutes
                )
            }
            // cold launch pending: words 로드 완료 후 딜레이를 두고 하이라이트
            // 0.4s → 0.7s: 탭이 렌더링되고 WordsView가 완전히 준비되기까지 여유 확보
            if let pending = pendingHighlightId, !store.words.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                    store.highlightedWordId = pending
                    pendingHighlightId = nil
                }
            }
        }
        // 문장 로드 완료 시: 위젯 갱신 + pending 딥링크 처리
        .onChange(of: store.sentences.count) { _, _ in
            WidgetDataWriter.writeSentences(store.sentences)
            if let pending = pendingHighlightSentenceId, !store.sentences.isEmpty {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                    store.highlightedSentenceId = pending
                    pendingHighlightSentenceId = nil
                }
            }
        }
        // 위젯 딥링크: japanesevocab://word/{id} / japanesevocab://sentence/{id}
        .onOpenURL { url in
            guard url.scheme == "japanesevocab" else { return }
            if url.host == "word",
               let wordId = url.pathComponents.last,
               !wordId.isEmpty {
                selectedTab = 0
                pendingHighlightId = wordId
                if !store.words.isEmpty {
                    // warm launch: 탭 전환 애니메이션(~0.3s) + 렌더링 여유 → 0.7s
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                        if pendingHighlightId == wordId {
                            store.highlightedWordId = wordId
                            pendingHighlightId = nil
                        }
                    }
                }
                // cold launch: onChange(of: store.words.count) 에서 처리
            } else if url.host == "sentence",
                      let sentenceId = url.pathComponents.last,
                      !sentenceId.isEmpty {
                selectedTab = 2
                pendingHighlightSentenceId = sentenceId
                if !store.sentences.isEmpty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                        if pendingHighlightSentenceId == sentenceId {
                            store.highlightedSentenceId = sentenceId
                            pendingHighlightSentenceId = nil
                        }
                    }
                }
                // cold launch: onChange(of: store.sentences.count) 에서 처리
            }
        }
    }
}
