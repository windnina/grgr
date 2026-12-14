import Foundation
import WidgetKit

// MARK: - WidgetDataWriter
// 위젯이 읽을 수 있도록 App Group 컨테이너에 단어/문장 데이터를 저장합니다.
//
// ⚠️ 사용 전 반드시:
//   1. Xcode → 프로젝트 → Signing & Capabilities → + → App Groups 추가 (메인앱 + 위젯 타겟 양쪽)
//   2. 아래 appGroupSuite 값을 실제 App Group ID로 교체하세요
//      (예: "group.com.yourname.JapaneseVocab")

let appGroupSuite = "group.JapaneseVocab"   // ← 실제 App Group ID로 교체

// 위젯과 공유하는 직렬화 모델 (앱 / 위젯 양쪽에서 동일 구조 사용)
struct WidgetWordData: Codable {
    let japanese: String
    let reading:  String
    let correct:  String
    let options:  [String]   // correct 포함 4개, shuffled
    let wordId:   String     // 딥링크용 단어 ID
}

struct WidgetSentenceData: Codable {
    let japanese:   String
    let reading:    String   // 한자를 히라가나로 치환한 전체 읽기
    let meaning:    String
    let sentenceId: String
}

enum WidgetDataWriter {
    /// 중요표시 단어로 위젯 엔트리를 만들어 App Group에 저장
    static func write(words: [Word]) {
        guard let ud = UserDefaults(suiteName: appGroupSuite) else { return }

        let memorized = words.filter { $0.memorized }
        guard memorized.count >= 4 else {
            ud.removeObject(forKey: "widgetEntries")
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        let entries: [WidgetWordData] = memorized.shuffled().prefix(50).map { word in
            let wrongPool = memorized
                .filter { $0.id != word.id }
                .shuffled().prefix(3)
                .map { $0.meaning }
            let options = ([word.meaning] + Array(wrongPool)).shuffled()
            return WidgetWordData(
                japanese: word.japanese,
                reading:  word.reading,
                correct:  word.meaning,
                options:  options,
                wordId:   word.id
            )
        }

        if let data = try? JSONEncoder().encode(entries) {
            ud.set(data, forKey: "widgetEntries")
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 문장 데이터를 App Group에 저장 (큰 위젯용)
    static func writeSentences(_ sentences: [Sentence]) {
        guard let ud = UserDefaults(suiteName: appGroupSuite) else { return }

        // 중요 문장 우선, 없으면 전체 사용
        let src = sentences.filter { $0.memorized }.isEmpty
            ? sentences
            : sentences.filter { $0.memorized }

        guard !src.isEmpty else {
            ud.removeObject(forKey: "widgetSentences")
            WidgetCenter.shared.reloadAllTimelines()
            return
        }

        let entries: [WidgetSentenceData] = src.shuffled().prefix(20).map { s in
            // 한자→히라가나 치환: 긴 키 먼저 처리해 겹침 방지
            let reading: String = {
                var r = s.japanese
                for (kanji, kana) in s.furiganaDict.sorted(by: { $0.key.count > $1.key.count }) {
                    r = r.replacingOccurrences(of: kanji, with: kana)
                }
                return r
            }()
            return WidgetSentenceData(japanese: s.japanese, reading: reading, meaning: s.meaning, sentenceId: s.id)
        }

        if let data = try? JSONEncoder().encode(entries) {
            ud.set(data, forKey: "widgetSentences")
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
