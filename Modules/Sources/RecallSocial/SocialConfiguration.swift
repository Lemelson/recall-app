import Foundation

/// Конфигурация социального бэкенда (зеркало `SharingConfiguration`):
/// значения приходят из Info.plist (`SUPABASE_URL` / `SUPABASE_ANON_KEY`
/// через Secrets.xcconfig) на старте приложения. Пока ключей нет —
/// работают локальные реализации (офлайн-профиль, локальные рейтинги);
/// добавление ключей переключает композицию на Supabase без правок UI.
public final class SocialConfiguration: @unchecked Sendable {
    public static let shared = SocialConfiguration()

    private let lock = NSLock()
    private var _supabaseURL: URL?
    private var _supabaseAnonKey: String?

    public init() {}

    public var supabaseURL: URL? {
        get { lock.lock(); defer { lock.unlock() }; return _supabaseURL }
        set {
            let validated = newValue.flatMap(Self.secureRemoteURL)
            lock.lock(); defer { lock.unlock() }
            _supabaseURL = validated
        }
    }

    public var supabaseAnonKey: String? {
        get { lock.lock(); defer { lock.unlock() }; return _supabaseAnonKey }
        set { lock.lock(); defer { lock.unlock() }; _supabaseAnonKey = newValue }
    }

    public var isConfigured: Bool { supabaseURL != nil && supabaseAnonKey?.isEmpty == false }

    /// Читает конфигурацию из Info.plist. Пустые значения и очевидные
    /// плейсхолдеры из Secrets.local.xcconfig.example («your-…») игнорируются
    /// (зеркало SharingConfiguration.loadFromBundle): иначе isConfigured
    /// «включал» бы несуществующий сервер.
    public func loadFromBundle(_ bundle: Bundle = .main) {
        if let urlString = bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
           let url = Self.secureRemoteURL(from: urlString),
           url.host()?.hasPrefix("your-") != true {
            supabaseURL = url
        }
        if let key = bundle.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String,
           !key.isEmpty, !key.contains("your-") {
            supabaseAnonKey = key
        }
    }

    /// App Store builds must never enable credentials against clear-text,
    /// local-loopback, or non-network URL schemes.
    private static func secureRemoteURL(from value: String) -> URL? {
        URL(string: value).flatMap(secureRemoteURL)
    }

    private static func secureRemoteURL(_ url: URL) -> URL? {
        guard url.scheme?.lowercased() == "https",
              let host = url.host()?.lowercased(),
              !host.isEmpty,
              host != "localhost",
              !host.hasSuffix(".localhost"),
              host != "::1",
              host != "0.0.0.0",
              host.split(separator: ".").first != "127"
        else { return nil }
        return url
    }
}
