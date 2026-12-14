import WidgetKit
import SwiftUI

// MARK: - App Group ID
private let appGroupSuite = "group.JapaneseVocab"   // ← Xcode에서 만든 App Group ID로 교체

// MARK: - 공유 데이터 모델
private struct WidgetWordData: Codable {
    let japanese: String
    let reading:  String
    let correct:  String
    let options:  [String]
    let wordId:   String
}

private struct WidgetSentenceData: Codable {
    let japanese:   String
    let furigana:   String
    let meaning:    String
    let sentenceId: String
}

// MARK: - Timeline Entry
struct QuizEntry: TimelineEntry {
    var date:     Date
    // 단어 퀴즈 (small / medium)
    let japanese: String
    let reading:  String
    let correct:  String
    let options:  [String]
    let wordId:   String
    // 문장 (medium / large)
    let sentenceJapanese: String
    let sentenceFurigana: String   // JSON: {"漢字": "よみ"}
    let sentenceMeaning:  String
    let sentenceId:       String

    static let placeholder = QuizEntry(
        date: Date(),
        japanese: "原則",
        reading:  "げんそく",
        correct:  "원칙",
        options:  ["원칙", "규칙", "법칙", "원리"],
        wordId:   "",
        sentenceJapanese: "彼は原則を守る人だ。",
        sentenceFurigana: "{\"彼\":\"かれ\",\"原則\":\"げんそく\",\"守\":\"まも\",\"人\":\"ひと\"}",
        sentenceMeaning:  "그는 원칙을 지키는 사람이다.",
        sentenceId: ""
    )
}

// MARK: - App Group 에서 데이터 읽기
private func loadWordEntries() -> [WidgetWordData] {
    guard
        let ud    = UserDefaults(suiteName: appGroupSuite),
        let data  = ud.data(forKey: "widgetEntries"),
        let items = try? JSONDecoder().decode([WidgetWordData].self, from: data),
        !items.isEmpty
    else { return [] }
    return items
}

private func loadSentenceEntries() -> [WidgetSentenceData] {
    guard
        let ud    = UserDefaults(suiteName: appGroupSuite),
        let data  = ud.data(forKey: "widgetSentences"),
        let items = try? JSONDecoder().decode([WidgetSentenceData].self, from: data),
        !items.isEmpty
    else { return [] }
    return items
}

// MARK: - Timeline Provider
struct QuizProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuizEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (QuizEntry) -> Void) {
        let words = loadWordEntries()
        let sents = loadSentenceEntries()
        let w = words.first
        let s = sents.first
        let entry = QuizEntry(
            date: Date(),
            japanese: w?.japanese ?? QuizEntry.placeholder.japanese,
            reading:  w?.reading  ?? QuizEntry.placeholder.reading,
            correct:  w?.correct  ?? QuizEntry.placeholder.correct,
            options:  w?.options  ?? QuizEntry.placeholder.options,
            wordId:   w?.wordId   ?? "",
            sentenceJapanese: s?.japanese   ?? QuizEntry.placeholder.sentenceJapanese,
            sentenceFurigana: s?.furigana   ?? QuizEntry.placeholder.sentenceFurigana,
            sentenceMeaning:  s?.meaning    ?? QuizEntry.placeholder.sentenceMeaning,
            sentenceId:       s?.sentenceId ?? ""
        )
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuizEntry>) -> Void) {
        let words = loadWordEntries()
        let sents = loadSentenceEntries()
        let now   = Date()
        let hour  = Calendar.current.component(.hour, from: now)

        let count = max(words.count, sents.count, 1)
        let entries: [QuizEntry] = (0..<min(12, count)).map { i in
            let wi = words.isEmpty ? nil : words[(hour + i) % words.count]
            let si = sents.isEmpty ? nil : sents[(hour + i) % sents.count]
            let e = QuizEntry(
                date: Calendar.current.date(byAdding: .hour, value: i, to: now) ?? now,
                japanese: wi?.japanese ?? QuizEntry.placeholder.japanese,
                reading:  wi?.reading  ?? QuizEntry.placeholder.reading,
                correct:  wi?.correct  ?? QuizEntry.placeholder.correct,
                options:  wi?.options  ?? QuizEntry.placeholder.options,
                wordId:   wi?.wordId   ?? "",
                sentenceJapanese: si?.japanese   ?? QuizEntry.placeholder.sentenceJapanese,
                sentenceFurigana: si?.furigana   ?? QuizEntry.placeholder.sentenceFurigana,
                sentenceMeaning:  si?.meaning    ?? QuizEntry.placeholder.sentenceMeaning,
                sentenceId:       si?.sentenceId ?? ""
            )
            return e
        }

        let refresh = Calendar.current.date(byAdding: .hour, value: 1, to: now) ?? now
        completion(Timeline(entries: entries.isEmpty ? [.placeholder] : entries, policy: .after(refresh)))
    }
}

// MARK: - Small Widget
private struct SmallView: View {
    let entry: QuizEntry

    var body: some View {
        VStack(spacing: 6) {
            Spacer()

            Text(entry.japanese)
                .font(.system(size: 76, weight: .bold))
                .minimumScaleFactor(0.3)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            if !entry.reading.isEmpty {
                Text(entry.reading)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.secondary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding()
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

// MARK: - Widget HFlowLayout (줄바꿈 Layout)
private struct WidgetHFlowLayout: Layout {
    var hSpacing: CGFloat = 0
    var vSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 320
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineH: CGFloat = 0
        for sv in subviews {
            let sz = sv.sizeThatFits(.unspecified)
            if x > 0 && x + sz.width > maxW { y += lineH + vSpacing; x = 0; lineH = 0 }
            x += sz.width + hSpacing
            lineH = max(lineH, sz.height)
        }
        return CGSize(width: maxW, height: y + lineH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxW = bounds.width
        var lines: [[(LayoutSubview, CGSize)]] = []
        var cur: [(LayoutSubview, CGSize)] = []
        var lineW: CGFloat = 0
        for sv in subviews {
            let sz = sv.sizeThatFits(.unspecified)
            if lineW > 0 && lineW + sz.width > maxW {
                lines.append(cur); cur = [(sv, sz)]; lineW = sz.width + hSpacing
            } else { cur.append((sv, sz)); lineW += sz.width + hSpacing }
        }
        if !cur.isEmpty { lines.append(cur) }
        var y = bounds.minY
        for line in lines {
            let lh = line.map { $0.1.height }.max() ?? 0
            var x = bounds.minX
            for (sv, sz) in line {
                sv.place(at: CGPoint(x: x, y: y + lh - sz.height), proposal: ProposedViewSize(sz))
                x += sz.width + hSpacing
            }
            y += lh + vSpacing
        }
    }
}

// MARK: - Widget 문장 텍스트뷰 (후리가나 per 한자 그룹)
private struct WidgetSentenceTextView: View {
    let text: String
    let furiganaDict: [String: String]
    var fontSize: CGFloat = 22

    struct Segment: Identifiable {
        let id = UUID()
        let chars: String
        let isKanji: Bool
        let furigana: String?
    }

    private var segments: [Segment] {
        var result: [Segment] = []
        var strIdx = text.startIndex
        while strIdx < text.endIndex {
            let ch = text[strIdx]
            let v = ch.unicodeScalars.first!.value
            if v >= 0x4E00 && v <= 0x9FFF {
                var group = String(ch)
                var nextIdx = text.index(after: strIdx)
                while nextIdx < text.endIndex {
                    let nc = text[nextIdx]
                    let nv = nc.unicodeScalars.first!.value
                    if nv >= 0x4E00 && nv <= 0x9FFF {
                        group.append(nc)
                        nextIdx = text.index(after: nextIdx)
                    } else { break }
                }
                let furi: String?
                if let f = furiganaDict[group], !f.isEmpty {
                    furi = f
                } else if group.count > 1 {
                    let combined = group.map { furiganaDict[String($0)] ?? "" }.joined()
                    furi = combined.isEmpty ? nil : combined
                } else {
                    let f = furiganaDict[group] ?? ""
                    furi = f.isEmpty ? nil : f
                }
                result.append(Segment(chars: group, isKanji: true, furigana: furi))
                strIdx = nextIdx
            } else {
                result.append(Segment(chars: String(ch), isKanji: false, furigana: nil))
                strIdx = text.index(after: strIdx)
            }
        }
        return result
    }

    var body: some View {
        WidgetHFlowLayout(hSpacing: 0, vSpacing: 0) {
            ForEach(segments) { seg in
                VStack(spacing: -2) {
                    if seg.isKanji, let furi = seg.furigana {
                        Text(furi)
                            .font(.system(size: fontSize * 0.42))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    Text(seg.chars)
                        .font(.system(size: fontSize, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .fixedSize()
                    Rectangle()
                        .fill(Color.clear)
                        .frame(height: 1)
                }
            }
        }
    }
}

// MARK: - Medium Widget
private struct MediumView: View {
    let entry: QuizEntry

    private var furiganaDict: [String: String] {
        guard !entry.sentenceFurigana.isEmpty,
              let data = entry.sentenceFurigana.data(using: .utf8),
              let dict = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return dict
    }

    // 최대 3줄(약 30자) 초과 시 말줄임표 처리
    private var displayText: String {
        let text = entry.sentenceJapanese
        let maxChars = 30
        guard text.count > maxChars else { return text }
        return String(text.prefix(maxChars - 1)) + "…"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetSentenceTextView(
                text: displayText,
                furiganaDict: furiganaDict,
                fontSize: 28
            )
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

// MARK: - Large Widget (문장)
private struct LargeView: View {
    let entry: QuizEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Image(systemName: "text.bubble")
                Text("오늘의 문장")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)

            Spacer()

            Text(entry.sentenceJapanese)
                .font(.system(size: 32, weight: .bold))
                .minimumScaleFactor(0.4)
                .lineLimit(6)
                .fixedSize(horizontal: false, vertical: true)

            Spacer().frame(height: 10)

            Text(entry.sentenceMeaning)
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding()
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

// MARK: - Entry View
struct QuizWidgetEntryView: View {
    @Environment(\.widgetFamily) var family
    let entry: QuizEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall:  SmallView(entry: entry)
            case .systemMedium: MediumView(entry: entry)
            case .systemLarge:  LargeView(entry: entry)
            default:            SmallView(entry: entry)
            }
        }
        .widgetURL(URL(string: family == .systemSmall
            ? "japanesevocab://word/\(entry.wordId)"
            : "japanesevocab://sentence/\(entry.sentenceId)"))
    }
}

// MARK: - Widget 설정
struct JapaneseVocabQuizWidget: Widget {
    let kind = "JapaneseVocabQuizWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuizProvider()) { entry in
            QuizWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("단어 퀴즈")
        .description("중요표시한 단어로 시험 문제를 보여줍니다.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
