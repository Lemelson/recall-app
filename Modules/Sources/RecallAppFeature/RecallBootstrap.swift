import Foundation
import RecallCore
import RecallScheduling
import RecallImporters
import RecallAI
import RecallSharing

/// Единая точка регистрации плагинов при старте. Добавление нового алгоритма,
/// шаблона карточки или импортера сводится к одной строке в соответствующем bootstrap.
public enum RecallBootstrap {
    private nonisolated(unsafe) static var configured = false

    public static func configure() {
        guard !configured else { return }
        configured = true
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        Importers.registerBuiltins()
        // Ключ OpenRouter инжектится из Info.plist (значение из gitignored xcconfig).
        let key = Bundle.main.object(forInfoDictionaryKey: "OPENROUTER_API_KEY") as? String
        AIConfiguration.shared.configure(apiKey: key)
        // Бэкенд шаринга (опционален; без него работает файловый обмен колодами).
        SharingConfiguration.shared.loadFromBundle()
    }
}
