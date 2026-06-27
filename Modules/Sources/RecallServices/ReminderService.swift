import Foundation
#if canImport(UserNotifications)
import UserNotifications
#endif

/// Локальные напоминания «пора учить карточки». Заглушка-обёртка над UserNotifications,
/// расширяется в фазе 2 (несколько напоминаний, умные интервалы).
public struct ReminderService: Sendable {
    public init() {}

    private static let identifier = "recall.daily.reminder"

    public func requestAuthorization() async -> Bool {
        #if canImport(UserNotifications)
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    public func scheduleDailyReminder(hour: Int, minute: Int) async {
        #if canImport(UserNotifications)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])

        let content = UNMutableNotificationContent()
        content.title = "Time to study"
        content.body = "Your cards are waiting — keep your streak alive."
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger)
        try? await center.add(request)
        #endif
    }

    public func cancelDailyReminder() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        #endif
    }
}
