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
    // 문장 (large)
    let sentenceJapanese: String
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
            var e = QuizEntry(
                date: Calendar.current.date(byAdding: .hour, value: i, to: now) ?? now,
                japanese: wi?.japanese ?? QuizEntry.placeholder.japanese,
                reading:  wi?.reading  ?? QuizEntry.placeholder.reading,
                correct:  wi?.correct  ?? QuizEntry.placeholder.correct,
                options:  wi?.options  ?? QuizEntry.placeholder.options,
                wordId:   wi?.wordId   ?? "",
                sentenceJapanese: si?.japanese   ?? QuizEntry.placeholder.sentenceJapanese,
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
                .minimumScaleFactor(0.15)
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

// MARK: - Medium Widget
private struct MediumView: View {
    let entry: QuizEntry
    private let cols = [GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: "pencil.and.list.clipboard")
                    Text("단어 퀴즈")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)

                Spacer()

                Text(entry.japanese)
                    .font(.system(size: 34, weight: .bold))
                    .minimumScaleFactor(0.4)
                    .lineLimit(2)

                if !entry.reading.isEmpty {
                    Text(entry.reading)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(entry.options, id: \.self) { opt in
                    Text(opt)
                        .font(.system(size: 12, weight: .medium))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(Color(UIColor.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .frame(maxWidth: .infinity)
        }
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
        .widgetURL(URL(string: family == .systemLarge
            ? "japanesevocab://sentence/\(entry.sentenceId)"
            : "japanesevocab://word/\(entry.wordId)"))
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
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
