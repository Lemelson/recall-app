import Foundation
#if canImport(UserNotifications)
import UserNotifications
#endif

/// Делегат UNUserNotificationCenter: баннер+звук в форграунде, по тапу — Home.
/// Живёт в shared: center.delegate — weak, кто-то должен держать сильную ссылку.
/// Связь с таб-баром — через NotificationCenter, чтобы не тянуть app-state сюда.
@MainActor
final class NotificationCoordinator: NSObject {
    static let shared = NotificationCoordinator()

    /// Пост при тапе по уведомлению; RootTabView слушает и открывает Home.
    static let openHomeTab = Notification.Name("recall.notification.openHomeTab")

    /// Ставит себя делегатом. Вызывается при старте, до показа уведомлений.
    func activate() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().delegate = self
        #endif
    }
}

#if canImport(UserNotifications)
// nonisolated: коллбеки центра приходят с произвольной очереди с не-Sendable
// аргументами — изолировать их на MainActor нельзя; состояние здесь не трогаем.
extension NotificationCoordinator: UNUserNotificationCenterDelegate {
    /// Напоминание видно и внутри приложения — иначе «включённые» напоминания
    /// молча пропадали бы, пока Recall открыт.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    /// Тап по напоминанию ведёт на Home — там кнопки «учить».
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Пост на MainActor: RootTabView меняет selectedTab в ответ.
        Task { @MainActor in
            NotificationCenter.default.post(name: Self.openHomeTab, object: nil)
        }
        completionHandler()
    }
}
#endif
