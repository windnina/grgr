import Foundation

struct Sentence: Identifiable, Codable, Hashable {
    var id: String
    var japanese: String   // s
    var reading: String
    var meaning: String    // t
    var memorized: Bool    // mem
    var furigana: String   // furi — JSON: {"漢字": "よみ"}
    var emphasis: String   // em   — 쉼표 구분 인덱스: "0,2,5"

    // MARK: - Convenience init

    init(
        id: String = UUID().uuidString,
        japanese: String,
        reading: String = "",
        meaning: String,
        memorized: Bool = false,
        furigana: String = "",
        emphasis: String = ""
    ) {
        self.id = id
        self.japanese = japanese
        self.reading = reading
        self.meaning = meaning
        self.memorized = memorized
        self.furigana = furigana
        self.emphasis = emphasis
    }

    // MARK: - Computed helpers

    /// 후리가나 딕셔너리: {"悲": "かなし", "歌": "うた"}
    var furiganaDict: [String: String] {
        guard !furigana.isEmpty,
              let data = furigana.data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: String]
        else { return [:] }
        return dict
    }

    /// 강조 인덱스 집합: Set([0, 2, 5])
    var emphasisSet: Set<Int> {
        guard !emphasis.isEmpty else { return [] }
        return Set(emphasis.split(separator: ",").compactMap {
            Int($0.trimmingCharacters(in: .whitespaces))
        })
    }

    // MARK: - Codable

    enum CodingKeys: String, CodingKey {
        case id, s, t, r, ruby, mem, furi, em
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id        = (try? c.decode(String.self, forKey: .id))   ?? UUID().uuidString
        japanese  = (try? c.decode(String.self, forKey: .s))    ?? ""
        meaning   = (try? c.decode(String.self, forKey: .t))
                 ?? (try? c.decode(String.self, forKey: .r))    ?? ""
        memorized = (try? c.decode(Bool.self,   forKey: .mem))  ?? false
        reading   = ""
        furigana  = (try? c.decode(String.self, forKey: .furi)) ?? ""
        emphasis  = (try? c.decode(String.self, forKey: .em))   ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id,        forKey: .id)
        try c.encode(japanese,  forKey: .s)
        try c.encode(meaning,   forKey: .t)
        try c.encode(meaning,   forKey: .r)
        try c.encode(memorized, forKey: .mem)
        if !furigana.isEmpty { try? c.encode(furigana, forKey: .furi) }
        if !emphasis.isEmpty { try? c.encode(emphasis, forKey: .em)   }
    }
}
