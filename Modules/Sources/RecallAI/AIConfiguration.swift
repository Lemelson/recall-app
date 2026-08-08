import Foundation

/// Конфигурация ИИ-слоя. Два источника ключа OpenRouter:
///  - бандловый (Info.plist ← gitignored xcconfig, только Debug-сборки),
///  - личный ключ пользователя (Keychain, Settings → AI) — приоритетнее.
/// Модуль не знает, откуда значения берутся; ключи не попадают в репозиторий.
/// Всё изменяемое состояние — за одним локом: читатели живут в фоновых тасках.
public final class AIConfiguration: @unchecked Sendable {
    public static let shared = AIConfiguration()
    public static let defaultChatModel = "deepseek/deepseek-v4-flash-0731"
    public static let defaultReasoningEffort = "high"

    private let lock = NSLock()
    private var _bundledKey: String?
    private var _personalKey: String?
    /// Модель генерации карточек (DeepSeek V4 Flash 0731) и транскрипции (Whisper turbo).
    private var _chatModel = AIConfiguration.defaultChatModel
    private var _transcriptionModel = "openai/whisper-large-v3-turbo"
    /// V4 Flash 0731 поддерживает high; он же является рекомендованным режимом.
    private var _reasoningEffort = AIConfiguration.defaultReasoningEffort

    public var chatModel: String {
        get { lock.lock(); defer { lock.unlock() }; return _chatModel }
        set { lock.lock(); defer { lock.unlock() }; _chatModel = newValue }
    }

    public var transcriptionModel: String {
        get { lock.lock(); defer { lock.unlock() }; return _transcriptionModel }
        set { lock.lock(); defer { lock.unlock() }; _transcriptionModel = newValue }
    }

    public var reasoningEffort: String {
        get { lock.lock(); defer { lock.unlock() }; return _reasoningEffort }
        set { lock.lock(); defer { lock.unlock() }; _reasoningEffort = newValue }
    }

    /// Личный ключ пользователя. nil/пустая строка — откат на бандловый.
    public var personalKey: String? {
        get { lock.lock(); defer { lock.unlock() }; return _personalKey }
        set {
            lock.lock(); defer { lock.unlock() }
            _personalKey = Self.normalized(newValue)
        }
    }

    /// Действующий ключ: личный приоритетнее бандлового.
    public var apiKey: String? {
        lock.lock(); defer { lock.unlock() }
        return _personalKey ?? _bundledKey
    }

    /// Доступны ли ИИ-функции (какой-нибудь ключ настроен).
    public var isEnabled: Bool { apiKey != nil }

    private init() {}

    /// Вызов из приложения при старте: инжект бандлового ключа.
    public func configure(apiKey: String?) {
        lock.lock(); defer { lock.unlock() }
        _bundledKey = Self.normalized(apiKey)
    }

    private static func normalized(_ key: String?) -> String? {
        let trimmed = key?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed?.isEmpty == false) ? trimmed : nil
    }
}
