import Foundation
import os
#if canImport(UserNotifications)
import UserNotifications
#endif

/// Локальные напоминания «пора учить карточки». Обёртка над UserNotifications;
/// состояние авторизации отдаётся наружу, чтобы UI не показывал «включено»,
/// когда система запретила уведомления.
public struct ReminderService: Sendable {
    /// Статус авторизации уведомлений в терминах фичи (без импорта UN в UI).
    public enum AuthorizationState: Sendable {
        case notDetermined, denied, authorized
    }

    private static let log = Logger(subsystem: "com.recall.app", category: "reminders")

    public init() {}

    private static let identifier = "recall.daily.reminder"

    public func requestAuthorization() async -> Bool {
        #if canImport(UserNotifications)
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            Self.log.error("Notification authorization failed: \(String(describing: error))")
            return false
        }
        #else
        return false
        #endif
    }

    /// Текущий статус — для сверки тумблера с реальностью (право могли отозвать
    /// в системных настройках, пока приложение спало).
    public func authorizationState() async -> AuthorizationState {
        #if canImport(UserNotifications)
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined: return .notDetermined
        case .denied:        return .denied
        default:             return .authorized   // authorized / provisional / ephemeral
        }
        #else
        return .denied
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
        do {
            try await center.add(request)
        } catch {
            Self.log.error("Reminder scheduling failed: \(String(describing: error))")
        }
        #endif
    }

    public func cancelDailyReminder() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        #endif
    }
}
