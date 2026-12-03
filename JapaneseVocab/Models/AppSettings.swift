import Foundation

struct AppSettings: Codable {
    var githubToken: String
    var githubOwner: String
    var githubRepo: String
    var googleTtsKey: String   // Google Cloud TTS API 키 (선택)

    var isConfigured: Bool {
        !githubToken.isEmpty && !githubOwner.isEmpty && !githubRepo.isEmpty
    }

    static let empty = AppSettings(githubToken: "", githubOwner: "", githubRepo: "", googleTtsKey: "")
}
