import Combine
import Foundation
import UserNotifications

// MARK: - NotificationManager
// 중요표시(★) 단어를 주기적으로 알려주는 로컬 푸시 알림 관리자

@MainActor
final class NotificationManager: ObservableObject {
    static let shared = NotificationManager()

    @Published var isAuthorized = false

    private init() {}

    // MARK: - 권한

    func requestPermission() async {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
            isAuthorized = granted
        } catch {
            isAuthorized = false
        }
    }

    func checkStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        isAuthorized = settings.authorizationStatus == .authorized
                    || settings.authorizationStatus == .provisional
    }

    // MARK: - 알림 예약

    /// 중요표시 단어를 shuffled 후 최대 64개 알림으로 미리 예약
    func schedule(words: [Word], intervalMinutes: Int) {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        guard !words.isEmpty, intervalMinutes > 0 else { return }

        let pool = Array(words.shuffled().prefix(64))
        let now  = Date()

        for (i, word) in pool.enumerated() {
            let content = UNMutableNotificationContent()
            content.title = word.japanese

            var parts: [String] = []
            if !word.reading.isEmpty { parts.append(word.reading) }
            if !word.meaning.isEmpty { parts.append(word.meaning) }
            content.body  = parts.joined(separator: "  →  ")
            content.sound = .default

            let fireDate = now.addingTimeInterval(Double(i + 1) * Double(intervalMinutes) * 60)
            let comps    = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: fireDate
            )
            let trigger  = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request  = UNNotificationRequest(
                identifier: "jvocab_\(i)", content: content, trigger: trigger
            )
            UNUserNotificationCenter.current().add(request)
        }
    }

    // MARK: - 취소

    func cancelAll() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
