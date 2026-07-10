import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Авторизация через Supabase GoTrue (`/auth/v1`). СКЕЛЕТ: формы запросов
/// боевые (signup / token?grant_type=password / logout / user), но пока ключи
/// (`SUPABASE_URL` / `SUPABASE_ANON_KEY`) не заданы, каждый вызов честно
/// бросает `.notConfigured` — подключение сервера станет заливкой ключей
/// плюс хранение refresh-токена в Keychain, без редизайна.
public struct SupabaseAuthBackend: AuthBackend {
    private let configuration: SocialConfiguration
    private let session: URLSession
    /// Access-токен текущей сессии (in-memory; долговременное хранение
    /// refresh-токена появится вместе с ключами).
    private let tokenBox = TokenBox()

    public init(configuration: SocialConfiguration = .shared, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    public var isRemote: Bool { true }

    public func currentUser() async throws -> SocialUser? {
        guard let token = tokenBox.token else { return nil }
        var request = try makeRequest(path: "/auth/v1/user", accessToken: token)
        request.httpMethod = "GET"
        let data = try await perform(request)
        return try Self.decodeUser(from: data)
    }

    public func signIn(email: String, password: String) async throws -> SocialUser {
        var request = try makeRequest(
            path: "/auth/v1/token",
            queryItems: [URLQueryItem(name: "grant_type", value: "password")]
        )
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(Credentials(email: email, password: password))
        let data = try await perform(request)
        return try storeSession(from: data)
    }

    public func signUp(email: String, password: String) async throws -> SocialUser {
        var request = try makeRequest(path: "/auth/v1/signup")
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(Credentials(email: email, password: password))
        let data = try await perform(request)
        return try storeSession(from: data)
    }

    public func signOut() async throws {
        guard let token = tokenBox.token else { return }
        var request = try makeRequest(path: "/auth/v1/logout", accessToken: token)
        request.httpMethod = "POST"
        _ = try await perform(request)
        tokenBox.token = nil
    }

    @discardableResult
    public func updateProfile(_ update: ProfileUpdate) async throws -> SocialUser {
        guard let token = tokenBox.token else { throw SocialError.notSignedIn }
        var request = try makeRequest(path: "/auth/v1/user", accessToken: token)
        request.httpMethod = "PUT"
        // Профиль живёт в user_metadata (GoTrue: ключ `data`).
        var metadata: [String: String?] = [:]
        if let name = update.displayName { metadata["display_name"] = name }
        if let emoji = update.avatarEmoji { metadata["avatar_emoji"] = emoji }
        if let color = update.avatarColorRaw { metadata["avatar_color"] = color }
        if let bio = update.bio { metadata["bio"] = bio }
        request.httpBody = try JSONSerialization.data(withJSONObject: ["data": metadata as Any])
        let data = try await perform(request)
        return try Self.decodeUser(from: data)
    }

    // MARK: Внутреннее

    private struct Credentials: Encodable {
        let email: String
        let password: String
    }

    /// Ответ GoTrue: сессия с токеном и пользователем внутри.
    private struct SessionResponse: Decodable {
        let access_token: String?
        let user: UserPayload?
    }

    private struct UserPayload: Decodable {
        let id: UUID
        let email: String?
        let created_at: Date?
        let user_metadata: [String: String]?
    }

    private func storeSession(from data: Data) throws -> SocialUser {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let response = try? decoder.decode(SessionResponse.self, from: data),
              let payload = response.user else {
            throw SocialError.invalidResponse
        }
        tokenBox.token = response.access_token
        return Self.user(from: payload)
    }

    private static func decodeUser(from data: Data) throws -> SocialUser {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let payload = try? decoder.decode(UserPayload.self, from: data) else {
            throw SocialError.invalidResponse
        }
        return user(from: payload)
    }

    private static func user(from payload: UserPayload) -> SocialUser {
        let metadata = payload.user_metadata ?? [:]
        return SocialUser(
            id: payload.id,
            email: payload.email,
            displayName: metadata["display_name"]
                ?? payload.email.map(SocialUser.suggestedName(fromEmail:))
                ?? "Learner",
            avatarEmoji: metadata["avatar_emoji"] ?? SocialUser.defaultAvatarEmoji,
            avatarColorRaw: metadata["avatar_color"] ?? SocialUser.defaultAvatarColorRaw,
            bio: metadata["bio"],
            joinedAt: payload.created_at ?? .now,
            isRemote: true
        )
    }

    private func makeRequest(
        path: String,
        queryItems: [URLQueryItem] = [],
        accessToken: String? = nil
    ) throws -> URLRequest {
        guard let base = configuration.supabaseURL, let anonKey = configuration.supabaseAnonKey else {
            throw SocialError.notConfigured
        }
        var components = URLComponents(url: base.appending(path: path), resolvingAgainstBaseURL: false)!
        if !queryItems.isEmpty { components.queryItems = queryItems }
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 30
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(accessToken ?? anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SocialError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            let message = String(data: data.prefix(200), encoding: .utf8)
            throw SocialError.http(http.statusCode, message)
        }
        return data
    }

    /// Потокобезопасная коробка для access-токена (struct-бэкенд копируется,
    /// класс внутри — общая сессия у всех копий).
    private final class TokenBox: @unchecked Sendable {
        private let lock = NSLock()
        private var _token: String?
        var token: String? {
            get { lock.lock(); defer { lock.unlock() }; return _token }
            set { lock.lock(); defer { lock.unlock() }; _token = newValue }
        }
    }
}
