import RecallCore
import RecallScheduling
import RecallImporters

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
    }
}
