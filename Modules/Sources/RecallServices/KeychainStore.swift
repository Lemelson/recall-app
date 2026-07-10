import Foundation
import Security

/// Обёртка над Keychain (kSecClassGenericPassword) без внешних зависимостей.
/// Хранит личные секреты пользователя (API-ключи) вне UserDefaults/SwiftData.
public struct KeychainStore: Sendable {
    /// Имена записей — в одном месте, чтобы bootstrap и Settings не разошлись.
    public enum Keys {
        /// Личный ключ OpenRouter (Settings → AI), приоритетнее бандлового.
        public static let openRouterAPIKey = "openrouter.personal.key"
    }

    public struct KeychainError: Error, Sendable {
        public let status: OSStatus
    }

    private let service: String

    public init(service: String = "com.recall.app") {
        self.service = service
    }

    /// Чтение не бросает: отсутствие записи и сбой равнозначны «ключа нет».
    public func string(for key: String) -> String? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = kCFBooleanTrue as Any
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func set(_ value: String, for key: String) throws {
        let data = Data(value.utf8)
        let update = SecItemUpdate(
            baseQuery(for: key) as CFDictionary,
            [kSecValueData as String: data] as CFDictionary
        )
        guard update != errSecSuccess else { return }
        guard update == errSecItemNotFound else { throw KeychainError(status: update) }

        var query = baseQuery(for: key)
        query[kSecValueData as String] = data
        // AfterFirstUnlock: ключ читается на старте приложения, ThisDeviceOnly не
        // нужен — бэкап ключа на новый девайс удобнее пользователю.
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let add = SecItemAdd(query as CFDictionary, nil)
        guard add == errSecSuccess else { throw KeychainError(status: add) }
    }

    public func remove(_ key: String) throws {
        let status = SecItemDelete(baseQuery(for: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status)
        }
    }

    private func baseQuery(for key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
        ]
    }
}
