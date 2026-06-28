import Foundation

/// Конфигурация ИИ-слоя. Ключ OpenRouter инжектится из приложения на старте
/// (из gitignored xcconfig → Info.plist), поэтому модуль не знает, откуда он берётся,
/// а сам ключ никогда не попадает в репозиторий.
public final class AIConfiguration: @unchecked Sendable {
    public static let shared = AIConfiguration()

    private let lock = NSLock()
    private var _apiKey: String?

    /// Модель генерации карточек (DeepSeek V4 Flash) и транскрипции (Whisper turbo).
    public var chatModel: String = "deepseek/deepseek-v4-flash"
    public var transcriptionModel: String = "openai/whisper-large-v3-turbo"
    /// Уровень «размышления» DeepSeek (предпоследний — высокий, не максимальный).
    public var reasoningEffort: String = "high"

    public var apiKey: String? {
        get { lock.lock(); defer { lock.unlock() }; return _apiKey }
        set {
            lock.lock(); defer { lock.unlock() }
            let trimmed = newValue?.trimmingCharacters(in: .whitespacesAndNewlines)
            _apiKey = (trimmed?.isEmpty == false) ? trimmed : nil
        }
    }

    /// Доступны ли ИИ-функции (ключ настроен).
    public var isEnabled: Bool { apiKey != nil }

    private init() {}

    /// Удобный вызов из приложения при старте.
    public func configure(apiKey: String?) {
        self.apiKey = apiKey
    }
}
