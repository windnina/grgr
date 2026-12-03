import Foundation

struct Kanji: Identifiable, Codable, Hashable {
    var id: UUID
    var character: String
    var onyomi: String
    var kunyomi: String
    var meaning: String
    var examples: [String]
    var memorized: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        character: String,
        onyomi: String = "",
        kunyomi: String = "",
        meaning: String,
        examples: [String] = [],
        memorized: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.character = character
        self.onyomi = onyomi
        self.kunyomi = kunyomi
        self.meaning = meaning
        self.examples = examples
        self.memorized = memorized
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id        = (try? c.decode(UUID.self,     forKey: .id))         ?? UUID()
        character = (try? c.decode(String.self,   forKey: .character))  ?? ""
        onyomi    = (try? c.decode(String.self,   forKey: .onyomi))     ?? ""
        kunyomi   = (try? c.decode(String.self,   forKey: .kunyomi))    ?? ""
        meaning   = (try? c.decode(String.self,   forKey: .meaning))    ?? ""
        examples  = (try? c.decode([String].self, forKey: .examples))   ?? []
        memorized = (try? c.decode(Bool.self,     forKey: .memorized))  ?? false
        createdAt = (try? c.decode(Date.self,     forKey: .createdAt))  ?? Date()
    }
}
