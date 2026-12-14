import SwiftUI

// SF Symbol을 outline(라인) 스타일로 탭바 아이콘 생성 (SwiftUI 자동 fill 변환 방지)
private func tabIcon(_ systemName: String) -> Image {
    let uiImage = UIImage(systemName: systemName)?
        .withRenderingMode(.alwaysTemplate) ?? UIImage()
    return Image(uiImage: uiImage)
}

// "あ" 텍스트를 탭바 아이콘용 template UIImage로 변환
private func wordTabIcon() -> Image {
    let font = UIFont.systemFont(ofSize: 26, weight: .bold)
    let text = "あ" as NSString
    let attrs: [NSAttributedString.Key: Any] = [.font: font]
    let size = text.size(withAttributes: attrs)
    let renderer = UIGraphicsImageRenderer(size: size)
    let uiImage = renderer.image { _ in
        text.draw(at: .zero, withAttributes: attrs)
    }.withRenderingMode(.alwaysTemplate)
    return Image(uiImage: uiImage)
}

// "漢" 텍스트를 탭바 아이콘용 template UIImage로 변환
private func kanjiTabIcon() -> Image {
    let font = UIFont.systemFont(ofSize: 24.7, weight: .bold)
    let text = "字" as NSString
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
                .tabItem { wordTabIcon(); Text("단어") }
                .tag(0)
            KanjiView()
                .tabItem { kanjiTabIcon(); Text("한자") }
                .tag(1)
            SentencesView()
                .tabItem { tabIcon("text.bubble"); Text("문장") }
                .tag(2)
            QuizView()
                .tabItem { tabIcon("square.and.pencil"); Text("시험") }
                .tag(3)
            SettingsView()
                .tabItem { tabIcon("slider.horizontal.3"); Text("설정") }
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
                    // warm launch: 탭 전환 후 짧은 딜레이로 하이라이트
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
                // 위젯 클릭 시 문장 리셔플 (새 문장이 표시되도록)
                WidgetDataWriter.writeSentences(store.sentences)
                pendingHighlightSentenceId = sentenceId
                if !store.sentences.isEmpty {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                        if pendingHighlightSentenceId == sentenceId {
                            store.highlightedSentenceId = sentenceId
                            pendingHighlightSentenceId = nil
                        }
                    }
                } else if !store.isLoading && store.settings.isConfigured {
                    // 문장 탭이 비어있으면 즉시 로드 트리거
                    Task { await store.loadData() }
                }
                // cold launch: onChange(of: store.sentences.count) 에서 처리
            }
        }
    }
}
