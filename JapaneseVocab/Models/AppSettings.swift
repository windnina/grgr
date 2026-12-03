import Foundation

struct AppSettings: Codable {
    var githubToken: String
    var githubOwner: String
    var githubRepo: String
    var googleTtsKey: String   // Google Cloud TTS API 키 (선택)

    var isConfigured: Bool {
        !githubToken.isEmpty && !githubOwner.isEmpty && !githubRepo.isEmpty
    }

    static let empty = AppSettings(githubToken: "", githubOwner: "", githubRepo: "")

    init(githubToken: String, githubOwner: String, githubRepo: String, googleTtsKey: String = "") {
        self.githubToken  = githubToken
        self.githubOwner  = githubOwner
        self.githubRepo   = githubRepo
        self.googleTtsKey = googleTtsKey
    }

    // 기존 UserDefaults에 googleTtsKey가 없어도 디코드 성공하도록 커스텀 구현
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        githubToken  = try c.decode(String.self, forKey: .githubToken)
        githubOwner  = try c.decode(String.self, forKey: .githubOwner)
        githubRepo   = try c.decode(String.self, forKey: .githubRepo)
        googleTtsKey = (try? c.decode(String.self, forKey: .googleTtsKey)) ?? ""
    }
}
