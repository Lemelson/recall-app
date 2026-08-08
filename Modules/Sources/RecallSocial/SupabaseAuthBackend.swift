import Foundation
import RecallSharing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Авторизация через Supabase GoTrue (`/auth/v1`) с восстанавливаемой Keychain-
/// сессией и однократным обновлением access token при истечении или HTTP 401.
public struct SupabaseAuthBackend: AuthBackend, SharingAccessTokenProvider {
    private let configuration: SocialConfiguration
    private let session: URLSession
    private let sessionStore: any AuthSessionStore
    private let now: @Sendable () -> Date

    public init(
        configuration: SocialConfiguration = .shared,
        session: URLSession = .shared,
        sessionStore: any AuthSessionStore = KeychainAuthSessionStore(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.configuration = configuration
        self.session = session
        self.sessionStore = sessionStore
        self.now = now
    }

    public var isRemote: Bool { true }

    /// Returns a usable access token for other Supabase clients sharing this
    /// secure session store. `forceRefresh` supports one retry after a 401.
    public func validAccessToken(forceRefresh: Bool = false) async throws -> String {
        guard var authSession = try loadSession() else {
            throw SocialError.notSignedIn
        }
        if forceRefresh || authSession.expiresAt <= now().addingTimeInterval(30) {
            authSession = try await refreshSession(using: authSession.refreshToken)
        }
        return authSession.accessToken
    }

    public func currentUser() async throws -> SocialUser? {
        guard try loadSession() != nil else { return nil }
        let data = try await performAuthenticated(path: "/auth/v1/user", method: "GET")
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
        return try storeLoginSession(from: data, confirmationRequiredWhenMissing: false)
    }

    public func signUp(email: String, password: String) async throws -> SocialUser {
        var request = try makeRequest(path: "/auth/v1/signup")
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(Credentials(email: email, password: password))
        let data = try await perform(request)
        return try storeLoginSession(from: data, confirmationRequiredWhenMissing: true)
    }

    public func signOut() async throws {
        let stored = try loadSession()
        var remoteError: Error?
        if let stored {
            do {
                var request = try makeRequest(path: "/auth/v1/logout", accessToken: stored.accessToken)
                request.httpMethod = "POST"
                _ = try await perform(request)
            } catch {
                remoteError = error
            }
        }
        try clearSession()
        if let remoteError { throw remoteError }
    }

    public func deleteAccount() async throws {
        _ = try await performAuthenticated(
            path: "/rest/v1/rpc/delete_own_account",
            method: "POST",
            body: Data("{}".utf8)
        )
        try clearSession()
    }

    @discardableResult
    public func updateProfile(_ update: ProfileUpdate) async throws -> SocialUser {
        // Профиль живёт в user_metadata (GoTrue: ключ `data`).
        var metadata: [String: Any] = [:]
        if let name = update.displayName { metadata["display_name"] = name }
        if let emoji = update.avatarEmoji { metadata["avatar_emoji"] = emoji }
        if let color = update.avatarColorRaw { metadata["avatar_color"] = color }
        if let bio = update.bio { metadata["bio"] = bio ?? NSNull() }
        let body = try JSONSerialization.data(withJSONObject: ["data": metadata])
        let data = try await performAuthenticated(path: "/auth/v1/user", method: "PUT", body: body)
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
        let refresh_token: String?
        let expires_in: Double?
        let expires_at: Double?
        let user: UserPayload?
    }

    private struct UserPayload: Decodable {
        let id: UUID
        let email: String?
        let created_at: Date?
        let user_metadata: UserMetadata?
    }

    /// Supabase adds boolean/system keys such as `email_verified` alongside
    /// app-owned strings. Decode the string values we use and ignore unrelated
    /// JSON types instead of rejecting the whole authenticated user.
    private struct UserMetadata: Decodable {
        private let strings: [String: String]

        subscript(_ key: String) -> String? { strings[key] }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: MetadataKey.self)
            strings = container.allKeys.reduce(into: [:]) { result, key in
                if let value = try? container.decode(String.self, forKey: key) {
                    result[key.stringValue] = value
                }
            }
        }
    }

    private struct MetadataKey: CodingKey {
        let stringValue: String
        let intValue: Int? = nil

        init?(stringValue: String) {
            self.stringValue = stringValue
        }

        init?(intValue: Int) {
            return nil
        }
    }

    private func storeLoginSession(
        from data: Data,
        confirmationRequiredWhenMissing: Bool
    ) throws -> SocialUser {
        let response = try decodeSessionResponse(from: data)
        guard let payload = response.user else {
            throw SocialError.invalidResponse
        }
        guard let authSession = makeSession(from: response) else {
            throw confirmationRequiredWhenMissing
                ? SocialError.emailConfirmationRequired
                : SocialError.invalidResponse
        }
        try saveSession(authSession)
        return Self.user(from: payload)
    }

    private func decodeSessionResponse(from data: Data) throws -> SessionResponse {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let response = try? decoder.decode(SessionResponse.self, from: data) else {
            throw SocialError.invalidResponse
        }
        return response
    }

    private func makeSession(from response: SessionResponse) -> AuthSession? {
        guard let accessToken = response.access_token, !accessToken.isEmpty,
              let refreshToken = response.refresh_token, !refreshToken.isEmpty else {
            return nil
        }
        let expiresAt = response.expires_at.map(Date.init(timeIntervalSince1970:))
            ?? now().addingTimeInterval(response.expires_in ?? 3_600)
        return AuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAt: expiresAt
        )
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
        let metadata = payload.user_metadata
        return SocialUser(
            id: payload.id,
            email: payload.email,
            displayName: metadata?["display_name"]
                ?? payload.email.map(SocialUser.suggestedName(fromEmail:))
                ?? "Learner",
            avatarEmoji: metadata?["avatar_emoji"] ?? SocialUser.defaultAvatarEmoji,
            avatarColorRaw: metadata?["avatar_color"] ?? SocialUser.defaultAvatarColorRaw,
            bio: metadata?["bio"],
            joinedAt: payload.created_at ?? .now,
            isRemote: true
        )
    }

    private func performAuthenticated(
        path: String,
        method: String,
        body: Data? = nil
    ) async throws -> Data {
        guard var authSession = try loadSession() else {
            throw SocialError.notSignedIn
        }

        var didRefresh = false
        if authSession.expiresAt <= now().addingTimeInterval(30) {
            authSession = try await refreshSession(using: authSession.refreshToken)
            didRefresh = true
        }

        do {
            return try await performAuthenticatedRequest(
                path: path,
                method: method,
                body: body,
                accessToken: authSession.accessToken
            )
        } catch SocialError.http(401, _) where !didRefresh {
            authSession = try await refreshSession(using: authSession.refreshToken)
            return try await performAuthenticatedRequest(
                path: path,
                method: method,
                body: body,
                accessToken: authSession.accessToken
            )
        } catch SocialError.http(401, _) {
            try clearSession()
            throw SocialError.notSignedIn
        }
    }

    private func performAuthenticatedRequest(
        path: String,
        method: String,
        body: Data?,
        accessToken: String
    ) async throws -> Data {
        var request = try makeRequest(path: path, accessToken: accessToken)
        request.httpMethod = method
        request.httpBody = body
        return try await perform(request)
    }

    private func refreshSession(using refreshToken: String) async throws -> AuthSession {
        var request = try makeRequest(
            path: "/auth/v1/token",
            queryItems: [URLQueryItem(name: "grant_type", value: "refresh_token")]
        )
        request.httpMethod = "POST"
        struct RefreshBody: Encodable { let refresh_token: String }
        request.httpBody = try JSONEncoder().encode(RefreshBody(refresh_token: refreshToken))

        do {
            let response = try decodeSessionResponse(from: try await perform(request))
            guard let refreshed = makeSession(from: response) else {
                throw SocialError.invalidResponse
            }
            try saveSession(refreshed)
            return refreshed
        } catch SocialError.http(let status, _) where status == 400 || status == 401 {
            try clearSession()
            throw SocialError.notSignedIn
        }
    }

    private func loadSession() throws -> AuthSession? {
        do {
            return try sessionStore.load()
        } catch {
            throw SocialError.secureStorage
        }
    }

    private func saveSession(_ authSession: AuthSession) throws {
        do {
            try sessionStore.save(authSession)
        } catch {
            throw SocialError.secureStorage
        }
    }

    private func clearSession() throws {
        do {
            try sessionStore.clear()
        } catch {
            throw SocialError.secureStorage
        }
    }

    private func makeRequest(
        path: String,
        queryItems: [URLQueryItem] = [],
        accessToken: String? = nil
    ) throws -> URLRequest {
        guard let base = configuration.supabaseURL, let anonKey = configuration.supabaseAnonKey else {
            throw SocialError.notConfigured
        }
        guard var components = URLComponents(
            url: base.appending(path: path),
            resolvingAgainstBaseURL: false
        ) else {
            throw SocialError.invalidResponse
        }
        if !queryItems.isEmpty { components.queryItems = queryItems }
        guard let url = components.url else { throw SocialError.invalidResponse }
        var request = URLRequest(url: url)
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
            // Authentication responses may contain sensitive fields. Keep the
            // status, but never surface or log the response body.
            throw SocialError.http(http.statusCode, nil)
        }
        return data
    }
}
