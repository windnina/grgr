import Foundation

struct AppSettings: Codable {
    var githubToken:  String
    var githubOwner:  String
    var githubRepo:   String
    var googleTtsKey: String   // Google Cloud TTS API 키 (선택)
    var currentUser:  String   // "yd" | "kony"

    // 푸시 알림
    var notificationsEnabled:        Bool
    var notificationIntervalMinutes: Int   // 30 / 60 / 120 / 180

    var isConfigured: Bool {
        !githubToken.isEmpty && !githubOwner.isEmpty && !githubRepo.isEmpty
    }

    static let empty = AppSettings(githubToken: "", githubOwner: "", githubRepo: "")

    init(
        githubToken:  String,
        githubOwner:  String,
        githubRepo:   String,
        googleTtsKey: String = "",
        currentUser:  String = "yd",
        notificationsEnabled:        Bool = false,
        notificationIntervalMinutes: Int  = 60
    ) {
        self.githubToken  = githubToken
        self.githubOwner  = githubOwner
        self.githubRepo   = githubRepo
        self.googleTtsKey = googleTtsKey
        self.currentUser  = currentUser
        self.notificationsEnabled        = notificationsEnabled
        self.notificationIntervalMinutes = notificationIntervalMinutes
    }

    // 기존 UserDefaults에 없는 필드도 디코드 성공하도록 커스텀 구현
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        githubToken  = try c.decode(String.self, forKey: .githubToken)
        githubOwner  = try c.decode(String.self, forKey: .githubOwner)
        githubRepo   = try c.decode(String.self, forKey: .githubRepo)
        googleTtsKey = (try? c.decode(String.self, forKey: .googleTtsKey)) ?? ""
        currentUser  = (try? c.decode(String.self, forKey: .currentUser))  ?? "yd"
        notificationsEnabled        = (try? c.decode(Bool.self, forKey: .notificationsEnabled))        ?? false
        notificationIntervalMinutes = (try? c.decode(Int.self,  forKey: .notificationIntervalMinutes)) ?? 60
    }
}
