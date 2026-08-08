import Foundation

/// Контракт авторизации/профиля. UI работает только с этим протоколом:
/// сейчас за ним локальный офлайн-профиль, позже — Supabase GoTrue,
/// и подмена бэкенда не трогает экраны (паттерн SharingBackend).
public protocol AuthBackend: Sendable {
    /// true — бэкенд серверный; false — локальный офлайн-профиль.
    /// UI по этому флагу показывает честную пометку «Offline profile».
    var isRemote: Bool { get }

    /// Текущий пользователь (nil — не вошёл).
    func currentUser() async throws -> SocialUser?

    /// Вход. Локальный бэкенд принимает любые валидные по форме данные
    /// и создаёт/активирует профиль на устройстве.
    func signIn(email: String, password: String) async throws -> SocialUser

    /// Регистрация. Локально эквивалентна входу (аккаунтов на сервере нет).
    func signUp(email: String, password: String) async throws -> SocialUser

    /// Выход: сессия деактивируется, данные профиля сохраняются.
    func signOut() async throws

    /// Permanently removes the current local or remote account. Study data is
    /// managed separately and is not implicitly erased by this operation.
    func deleteAccount() async throws

    /// Частичное обновление профиля (nil-поля не меняются).
    @discardableResult
    func updateProfile(_ update: ProfileUpdate) async throws -> SocialUser
}
