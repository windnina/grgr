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
        case id, k, h, r, km, notes, ex, mem, imp, kimp, pron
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
        // mem 우선, 웹 구버전 imp 폴백 (하위호환)
        memorized = (try? c.decode(Bool.self, forKey: .mem)) ?? (try? c.decode(Bool.self, forKey: .imp)) ?? false
        // km: 웹은 Array로 저장할 수 있음 — String, [String] 모두 지원
        var rawKm = ""
        if let s = try? c.decode(String.self, forKey: .km) {
            rawKm = s
        } else if let arr = try? c.decode([String].self, forKey: .km) {
            rawKm = arr.joined(separator: ",")
        }
        // 오염 데이터 자동 복구 (두 가지 케이스):
        // 1) km == meaning  → iOS 구버전 버그로 뜻이 그대로 복사된 경우
        // 2) 쉼표만 있음 (",", ",,") → 한자 편집창에서 모두 지웠을 때 생기는 빈 껍데기
        let tempMeaning = (try? c.decode(String.self, forKey: .r)) ?? ""
        let hasRealKmContent = rawKm.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .contains { !$0.isEmpty }
        km = (rawKm == tempMeaning || !hasRealKmContent) ? "" : rawKm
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

    // TTS에 사용할 텍스트: pron 설정에 따라 한자 또는 히라가나 반환
    var ttsText: String {
        switch pron {
        case "h": return reading.isEmpty ? japanese : reading
        default:  return japanese.isEmpty ? reading : japanese
        }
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
