import Foundation
import RecallCore
import RecallScheduling
import RecallImporters
import RecallAI
import RecallSharing
import RecallSocial
import RecallServices

/// Единая точка регистрации плагинов при старте. Добавление нового алгоритма,
/// шаблона карточки или импортера сводится к одной строке в соответствующем bootstrap.
/// @MainActor: вызывается один раз из инициализатора корневого view — флаг
/// configured не требует ни лока, ни nonisolated(unsafe).
@MainActor
public enum RecallBootstrap {
    private static var configured = false

    public static func configure() {
        guard !configured else { return }
        configured = true
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        Importers.registerBuiltins()
        // Бандловый ключ OpenRouter из Info.plist (значение из gitignored xcconfig,
        // только Debug); личный ключ из Keychain приоритетнее (Settings → AI).
        let bundledKey = Bundle.main.object(forInfoDictionaryKey: "OPENROUTER_API_KEY") as? String
        AIConfiguration.shared.configure(apiKey: bundledKey)
        AIConfiguration.shared.personalKey = KeychainStore().string(for: KeychainStore.Keys.openRouterAPIKey)
        // Бэкенд шаринга (опционален; без него работает файловый обмен колодами).
        SharingConfiguration.shared.loadFromBundle()
        // Социальный бэкенд (опционален; без ключей SocialStack выбирает
        // локальные реализации — профиль и рейтинги работают офлайн).
        SocialConfiguration.shared.loadFromBundle()
    }
}
