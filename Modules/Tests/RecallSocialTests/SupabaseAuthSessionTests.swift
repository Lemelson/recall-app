import Foundation
import Testing
@testable import RecallSocial

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite("Supabase auth session lifecycle", .serialized)
struct SupabaseAuthSessionTests {
    @Test("A new backend instance restores the securely persisted session")
    func restoresPersistedSession() async throws {
        let store = InMemoryAuthSessionStore()
        let backend = makeBackend(store: store) { request in
            if request.url?.path() == "/auth/v1/token" {
                return .json(Self.sessionJSON(access: "access-a", refresh: "refresh-a"))
            }
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-a")
            return .json(Self.userJSON)
        }

        _ = try await backend.signIn(email: "maria@example.com", password: "12345678")
        let persisted = try #require(store.session)
        #expect(persisted.accessToken == "access-a")
        #expect(persisted.refreshToken == "refresh-a")
        #expect(persisted.expiresAt > .now)

        let restored = makeBackend(store: store) { request in
            #expect(request.url?.path() == "/auth/v1/user")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-a")
            return .json(Self.userJSON)
        }
        let user = try await restored.currentUser()
        #expect(user?.email == "maria@example.com")
    }

    @Test("An expired session refreshes before requesting the current user")
    func refreshesExpiredSession() async throws {
        let store = InMemoryAuthSessionStore()
        try store.save(AuthSession(
            accessToken: "expired-access",
            refreshToken: "refresh-old",
            expiresAt: .distantPast
        ))
        let requests = AuthRequestRecorder()
        let backend = makeBackend(store: store) { request in
            requests.append(request)
            if request.url?.query?.contains("grant_type=refresh_token") == true {
                let body = Self.jsonBody(of: request)
                #expect(body["refresh_token"] == "refresh-old")
                return .json(Self.sessionJSON(access: "access-new", refresh: "refresh-new"))
            }
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-new")
            return .json(Self.userJSON)
        }

        _ = try await backend.currentUser()

        #expect(requests.paths == ["/auth/v1/token", "/auth/v1/user"])
        #expect(store.session?.accessToken == "access-new")
        #expect(store.session?.refreshToken == "refresh-new")
    }

    @Test("A 401 refreshes once and retries with the new access token")
    func refreshesAfterUnauthorized() async throws {
        let store = InMemoryAuthSessionStore()
        try store.save(AuthSession(
            accessToken: "access-old",
            refreshToken: "refresh-old",
            expiresAt: .distantFuture
        ))
        let requests = AuthRequestRecorder()
        let backend = makeBackend(store: store) { request in
            requests.append(request)
            if request.url?.query?.contains("grant_type=refresh_token") == true {
                return .json(Self.sessionJSON(access: "access-new", refresh: "refresh-new"))
            }
            if requests.count(path: "/auth/v1/user") == 1 {
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-old")
                return .json("{}", statusCode: 401)
            }
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-new")
            return .json(Self.userJSON)
        }

        let user = try await backend.currentUser()

        #expect(user?.displayName == "Maria")
        #expect(requests.paths == ["/auth/v1/user", "/auth/v1/token", "/auth/v1/user"])
    }

    @Test("Sign out clears the local session even when remote logout fails")
    func signOutAlwaysClearsSession() async throws {
        let store = InMemoryAuthSessionStore()
        try store.save(AuthSession(
            accessToken: "access-a",
            refreshToken: "refresh-a",
            expiresAt: .distantFuture
        ))
        let backend = makeBackend(store: store) { request in
            #expect(request.url?.path() == "/auth/v1/logout")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-a")
            return .json("{}", statusCode: 500)
        }

        await #expect(throws: SocialError.http(500, nil)) {
            try await backend.signOut()
        }
        #expect(store.session == nil)
    }

    @Test("Sign up without tokens requires email confirmation and stores nothing")
    func signUpRequiresEmailConfirmation() async throws {
        let store = InMemoryAuthSessionStore()
        let backend = makeBackend(store: store) { request in
            #expect(request.url?.path() == "/auth/v1/signup")
            return .json(#"{"user":"# + Self.userJSON + "}")
        }

        await #expect(throws: SocialError.emailConfirmationRequired) {
            _ = try await backend.signUp(email: "maria@example.com", password: "12345678")
        }
        #expect(store.session == nil)
    }

    @Test("Supabase boolean metadata does not break user decoding")
    func toleratesNonStringUserMetadata() async throws {
        let store = InMemoryAuthSessionStore()
        let backend = makeBackend(store: store) { request in
            #expect(request.url?.path() == "/auth/v1/token")
            return .json(
                """
                {
                  "access_token":"access-a",
                  "refresh_token":"refresh-a",
                  "expires_in":3600,
                  "user":{
                    "id":"8A107AF4-2802-4C04-9D54-9E2C78A04D24",
                    "email":"maria@example.com",
                    "user_metadata":{
                      "display_name":"Maria",
                      "email_verified":true,
                      "phone_verified":false
                    }
                  }
                }
                """
            )
        }

        let user = try await backend.signIn(
            email: "maria@example.com",
            password: "12345678"
        )

        #expect(user.displayName == "Maria")
        #expect(store.session?.accessToken == "access-a")
    }

    @Test("Clearing profile bio sends an explicit JSON null")
    func clearsProfileBio() async throws {
        let store = InMemoryAuthSessionStore()
        try store.save(AuthSession(
            accessToken: "access-a",
            refreshToken: "refresh-a",
            expiresAt: .distantFuture
        ))
        let backend = makeBackend(store: store) { request in
            #expect(request.url?.path() == "/auth/v1/user")
            #expect(request.httpMethod == "PUT")
            let body = Self.jsonObjectBody(of: request)
            let metadata = body["data"] as? [String: Any]
            #expect(metadata?["display_name"] as? String == "Maria")
            #expect(metadata?["bio"] is NSNull)
            return .json(Self.userJSON)
        }

        _ = try await backend.updateProfile(ProfileUpdate(
            displayName: "Maria",
            bio: .some(nil)
        ))
    }

    @Test("Account deletion refreshes after 401 and clears the session after success")
    func deletesRemoteAccountWithRefresh() async throws {
        let store = InMemoryAuthSessionStore()
        try store.save(AuthSession(
            accessToken: "access-old",
            refreshToken: "refresh-old",
            expiresAt: .distantFuture
        ))
        let requests = AuthRequestRecorder()
        let backend = makeBackend(store: store) { request in
            requests.append(request)
            if request.url?.query?.contains("grant_type=refresh_token") == true {
                return .json(Self.sessionJSON(access: "access-new", refresh: "refresh-new"))
            }
            #expect(request.url?.path() == "/rest/v1/rpc/delete_own_account")
            #expect(request.httpMethod == "POST")
            if requests.count(path: "/rest/v1/rpc/delete_own_account") == 1 {
                #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-old")
                return .json("{}", statusCode: 401)
            }
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-new")
            return .json("{}")
        }

        try await backend.deleteAccount()

        #expect(requests.paths == [
            "/rest/v1/rpc/delete_own_account",
            "/auth/v1/token",
            "/rest/v1/rpc/delete_own_account",
        ])
        #expect(store.session == nil)
    }

    private func makeBackend(
        store: InMemoryAuthSessionStore,
        handler: @escaping @Sendable (URLRequest) -> StubResponse
    ) -> SupabaseAuthBackend {
        SessionURLProtocol.handler = handler
        let configuration = SocialConfiguration()
        configuration.supabaseURL = URL(string: "https://auth.example.com")
        configuration.supabaseAnonKey = "anon-key"
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [SessionURLProtocol.self]
        return SupabaseAuthBackend(
            configuration: configuration,
            session: URLSession(configuration: sessionConfiguration),
            sessionStore: store
        )
    }

    private static func sessionJSON(access: String, refresh: String) -> String {
        """
        {
          "access_token":"\(access)",
          "refresh_token":"\(refresh)",
          "expires_in":3600,
          "user":\(userJSON)
        }
        """
    }

    private static let userJSON = """
    {
      "id":"8A107AF4-2802-4C04-9D54-9E2C78A04D24",
      "email":"maria@example.com",
      "user_metadata":{"display_name":"Maria"}
    }
    """

    private static func jsonBody(of request: URLRequest) -> [String: String] {
        if let data = request.httpBody {
            return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
        }
        guard let stream = request.httpBodyStream else {
            return [:]
        }
        stream.open()
        defer { stream.close() }
        guard let object = try? JSONSerialization.jsonObject(with: stream),
              let body = object as? [String: String] else {
            return [:]
        }
        return body
    }

    private static func jsonObjectBody(of request: URLRequest) -> [String: Any] {
        if let data = request.httpBody,
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return object
        }
        guard let stream = request.httpBodyStream else {
            return [:]
        }
        stream.open()
        defer { stream.close() }
        return (try? JSONSerialization.jsonObject(with: stream) as? [String: Any]) ?? [:]
    }
}

private final class InMemoryAuthSessionStore: AuthSessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: AuthSession?

    var session: AuthSession? {
        lock.withLock { stored }
    }

    func load() throws -> AuthSession? {
        lock.withLock { stored }
    }

    func save(_ session: AuthSession) throws {
        lock.withLock { stored = session }
    }

    func clear() throws {
        lock.withLock { stored = nil }
    }
}

private final class AuthRequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []

    func append(_ request: URLRequest) {
        lock.withLock { requests.append(request) }
    }

    var paths: [String] {
        lock.withLock { requests.compactMap { $0.url?.path() } }
    }

    func count(path: String) -> Int {
        lock.withLock { requests.count { $0.url?.path() == path } }
    }
}

private struct StubResponse: Sendable {
    let statusCode: Int
    let data: Data

    static func json(_ body: String, statusCode: Int = 200) -> StubResponse {
        StubResponse(statusCode: statusCode, data: Data(body.utf8))
    }
}

private final class SessionURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) -> StubResponse)?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = Self.handler?(request) ?? .json("{}", statusCode: 500)
        let http = HTTPURLResponse(
            url: request.url!,
            statusCode: response.statusCode,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: response.data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
