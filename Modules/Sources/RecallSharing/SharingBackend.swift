import Foundation

/// Короткий код колоды для обмена «вслух» (диктуется, помещается в сообщение).
public struct ShareCode: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue.uppercased() }

    /// Алфавит без неоднозначных символов (0/O, 1/I/L) — код легко диктовать.
    public static let alphabet = Array("23456789ABCDEFGHJKMNPQRSTUVWXYZ")
    public static let length = 8

    public static func generate() -> ShareCode {
        ShareCode(rawValue: String((0..<length).map { _ in alphabet.randomElement()! }))
    }

    /// Нормализация пользовательского ввода (пробелы, дефисы, регистр).
    public init(userInput: String) {
        let cleaned = userInput.uppercased().filter { Self.alphabet.contains($0) }
        self.init(rawValue: cleaned)
    }

    public var isPlausible: Bool { rawValue.count == Self.length }
    public var description: String { rawValue }
}

public enum SharingError: LocalizedError, Equatable {
    case notConfigured
    case codeNotFound
    case invalidResponse
    /// Payload из будущей версии формата — как FileError.unsupportedVersion,
    /// но для серверного пути.
    case unsupportedFormat(Int)
    case http(Int, String?)

    public var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Deck codes need the community backend, which isn't set up in this build. Sharing the deck as a file works without it."
        case .codeNotFound:
            return "No deck found for this code. Check the code and try again."
        case .invalidResponse:
            return "The sharing server returned something unexpected."
        case .unsupportedFormat(let version):
            return "This deck was shared by a newer version of Recall (format \(version)). Update the app to add it."
        case .http(let status, let message):
            return "Sharing server error (\(status))\(message.map { ": \($0)" } ?? "")."
        }
    }
}

/// Контракт серверного шаринга. UI работает только с этим протоколом:
/// подключение другого бэкенда (или собственного) не трогает экраны.
public protocol SharingBackend: Sendable {
    /// Бэкенд сконфигурирован и может ходить в сеть.
    var isConfigured: Bool { get }
    /// Публикует колоду, возвращает код для получателя.
    func publish(_ deck: SharedDeck) async throws -> ShareCode
    /// Скачивает колоду по коду.
    func fetch(_ code: ShareCode) async throws -> SharedDeck
}

/// Конфигурация шаринга (зеркало паттерна `AIConfiguration`): значения приходят
/// из Info.plist (`SUPABASE_URL` / `SUPABASE_ANON_KEY` через Secrets.xcconfig)
/// на старте приложения. Пока ключей нет — файловый шаринг работает, кодовый
/// показывает подсказку о настройке (см. SUPABASE_SETUP.md в корне репозитория).
public final class SharingConfiguration: @unchecked Sendable {
    public static let shared = SharingConfiguration()

    /// Публичный, чтобы тесты и превью могли собирать изолированные конфигурации.
    public init() {}

    private let lock = NSLock()
    private var _supabaseURL: URL?
    private var _supabaseAnonKey: String?

    public var supabaseURL: URL? {
        get { lock.lock(); defer { lock.unlock() }; return _supabaseURL }
        set { lock.lock(); defer { lock.unlock() }; _supabaseURL = newValue }
    }

    public var supabaseAnonKey: String? {
        get { lock.lock(); defer { lock.unlock() }; return _supabaseAnonKey }
        set { lock.lock(); defer { lock.unlock() }; _supabaseAnonKey = newValue }
    }

    public var isConfigured: Bool { supabaseURL != nil && supabaseAnonKey?.isEmpty == false }

    /// Читает конфигурацию из Info.plist. Пустые значения и очевидные
    /// плейсхолдеры из Secrets.local.xcconfig.example («your-…») игнорируются:
    /// иначе isConfigured включал бы кодовый шаринг против мёртвого проекта.
    public func loadFromBundle(_ bundle: Bundle = .main) {
        if let urlString = bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
           !urlString.isEmpty, let url = URL(string: urlString), url.scheme != nil,
           url.host()?.hasPrefix("your-") != true {
            supabaseURL = url
        }
        if let key = bundle.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String,
           !key.isEmpty, !key.contains("your-") {
            supabaseAnonKey = key
        }
    }

    /// Бэкенд по умолчанию для UI (Supabase поверх текущей конфигурации).
    public var defaultBackend: any SharingBackend { SupabaseSharingBackend(configuration: self) }
}
