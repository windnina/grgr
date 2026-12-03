import Foundation

struct Word: Identifiable, Codable, Hashable {
    var id: String
    var japanese: String   // k
    var reading: String    // h
    var meaning: String    // r
    var notes: String      // notes/ex (예문)
    var memorized: Bool    // mem
    var km: String         // 한자뜻 (comma-separated individual kanji meanings)
    var kimp: String       // 중요 한자 (comma-separated kanji chars)
    var pron: String       // 발음기준: "k"=한자(default), "h"=히라가나

    init(
        id: String = UUID().uuidString,
        japanese: String,
        reading: String = "",
        meaning: String,
        notes: String = "",
        memorized: Bool = false,
        km: String = "",
        kimp: String = "",
        pron: String = "k"
    ) {
        self.id = id
        self.japanese = japanese
        self.reading = reading
        self.meaning = meaning
        self.notes = notes
        self.memorized = memorized
        self.km = km
        self.kimp = kimp
        self.pron = pron
    }

    // 웹 형식: k=일본어(한자), h=히라가나읽기, r=한국어뜻
    enum CodingKeys: String, CodingKey {
        case id, k, h, r, km, notes, ex, mem, kimp, pron
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id        = (try? c.decode(String.self, forKey: .id))    ?? UUID().uuidString
        japanese  = (try? c.decode(String.self, forKey: .k))     ?? ""
        reading   = (try? c.decode(String.self, forKey: .h))     ?? ""
        meaning   = (try? c.decode(String.self, forKey: .r))     ?? ""
        // notes 또는 ex (웹 신버전은 ex 키 사용)
        let notesVal = (try? c.decode(String.self, forKey: .notes)) ?? ""
        let exVal    = (try? c.decode(String.self, forKey: .ex))    ?? ""
        notes     = notesVal.isEmpty ? exVal : notesVal
        memorized = (try? c.decode(Bool.self,   forKey: .mem))   ?? false
        // km: 웹은 Array로 저장할 수 있음 — String, [String] 모두 지원
        var rawKm = ""
        if let s = try? c.decode(String.self, forKey: .km) {
            rawKm = s
        } else if let arr = try? c.decode([String].self, forKey: .km) {
            rawKm = arr.joined(separator: ",")
        }
        // meaning 이 오염된 경우 자동 복구
        // (iOS 구버전이 km이 비어있을 때 meaning을 복사해 저장하던 버그)
        let tempMeaning = (try? c.decode(String.self, forKey: .r)) ?? ""
        km = (rawKm == tempMeaning) ? "" : rawKm
        // kimp: 웹은 Array로 저장할 수 있음 — String, [String] 모두 지원
        if let s = try? c.decode(String.self, forKey: .kimp) {
            kimp = s
        } else if let arr = try? c.decode([String].self, forKey: .kimp) {
            kimp = arr.joined(separator: ",")
        } else {
            kimp = ""
        }
        pron      = (try? c.decode(String.self, forKey: .pron))  ?? "k"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id,        forKey: .id)
        try c.encode(japanese,  forKey: .k)
        try c.encode(reading,   forKey: .h)
        try c.encode(meaning,   forKey: .r)
        // km: 훈음이 있을 때만 저장 — 없으면 키 생략 (웹 데이터 보호)
        if !km.isEmpty { try c.encode(km, forKey: .km) }
        try c.encode(notes,     forKey: .notes)
        try c.encode(notes,     forKey: .ex)
        try c.encode(memorized, forKey: .mem)
        if !kimp.isEmpty { try c.encode(kimp, forKey: .kimp) }
        if pron != "k"   { try c.encode(pron, forKey: .pron) }
    }
}
