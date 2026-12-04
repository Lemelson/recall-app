import Foundation
import Testing
import RecallSharing
@testable import RecallSocial

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite("Supabase social production contract", .serialized)
struct SupabaseSocialBackendTests {
    @Test("Catalog decodes a rich install payload")
    func catalogDecodesRichPayload() async throws {
        SocialURLProtocol.handler = { request in
            #expect(request.url?.path() == "/rest/v1/published_decks")
            #expect(request.httpMethod == "GET")
            return .json(Self.catalogJSON)
        }
        let backend = makeBackend()

        let decks = try await backend.catalog()

        let deck = try #require(decks.first)
        #expect(deck.id == "8a107af4-2802-4c04-9d54-9e2c78a04d24")
        #expect(deck.title == "Serbian essentials")
        #expect(deck.category == "Languages")
        #expect(deck.curated == false)
        #expect(deck.installPayload.noteTypeID == "language.serbian.travel")
        #expect(deck.installPayload.cards.first?.fields["serbianLatin"] == "Zdravo")
        #expect(deck.installPayload.cards.first?.reverse == true)
    }

    @Test("Catalog preserves valid rows when another deck ID is malformed")
    func catalogPreservesValidRowsAlongsideMalformedDeckID() async throws {
        let malformedRow = Self.catalogRowJSON.replacingOccurrences(
            of: "8a107af4-2802-4c04-9d54-9e2c78a04d24",
            with: "not-a-uuid"
        )
        SocialURLProtocol.handler = { _ in
            .json("[\(Self.catalogRowJSON),\(malformedRow)]")
        }

        let decks = try await makeBackend().catalog()

        #expect(decks.count == 1)
        #expect(decks.first?.id == "8a107af4-2802-4c04-9d54-9e2c78a04d24")
    }

    @Test("Catalog skips malformed payloads and unsupported deck formats")
    func catalogSkipsUnusablePayloadRows() async throws {
        let malformedPayloadRow = Self.catalogRowJSON.replacingOccurrences(
            of: #""cards":[{"#,
            with: #""cards":"malformed","discarded":[{"#
        )
        let unsupportedFormatRow = Self.catalogRowJSON.replacingOccurrences(
            of: #""formatVersion":2"#,
            with: #""formatVersion":999"#
        )
        SocialURLProtocol.handler = { _ in
            .json("[\(malformedPayloadRow),\(Self.catalogRowJSON),\(unsupportedFormatRow)]")
        }

        let decks = try await makeBackend().catalog()

        #expect(decks.count == 1)
        #expect(decks.first?.installPayload.formatVersion == SharedDeck.currentFormatVersion)
    }

    @Test("Catalog rejects a nonempty response when every row is unusable")
    func catalogRejectsAllInvalidRows() async {
        let malformedRow = Self.catalogRowJSON.replacingOccurrences(
            of: "8a107af4-2802-4c04-9d54-9e2c78a04d24",
            with: "not-a-uuid"
        )
        SocialURLProtocol.handler = { _ in .json("[\(malformedRow)]") }

        await #expect(throws: SocialError.invalidResponse) {
            try await makeBackend().catalog()
        }
    }

    @Test("Catalog distinguishes an empty array from an invalid response envelope")
    func catalogValidatesResponseEnvelope() async throws {
        SocialURLProtocol.handler = { _ in .json("[]") }
        #expect(try await makeBackend().catalog().isEmpty)

        SocialURLProtocol.handler = { _ in .json(#"{"deck_id":"not-an-array"}"#) }
        await #expect(throws: SocialError.invalidResponse) {
            try await makeBackend().catalog()
        }
    }

    @Test("Catalog rejects malformed JSON and preserves transport failures")
    func catalogDoesNotHideResponseFailures() async {
        SocialURLProtocol.handler = { _ in .json("[") }
        await #expect(throws: SocialError.invalidResponse) {
            try await makeBackend().catalog()
        }

        SocialURLProtocol.handler = { _ in .json("unavailable", statusCode: 503) }
        await #expect(throws: SocialError.http(503, "unavailable")) {
            try await makeBackend().catalog()
        }
    }

    @Test("Publishing sends the rich payload with the authenticated session")
    func publishUsesAuthenticatedRichPayload() async throws {
        let store = SocialMemorySessionStore(AuthSession(
            accessToken: "access-token",
            refreshToken: "refresh-token",
            expiresAt: .distantFuture
        ))
        SocialURLProtocol.handler = { request in
            #expect(request.url?.path() == "/rest/v1/published_decks")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-token")
            let body = Self.jsonObject(request)
            #expect(body["category"] as? String == "Languages")
            let payload = body["payload"] as? [String: Any]
            #expect(payload?["noteTypeID"] as? String == "language.serbian.travel")
            return .json("")
        }
        let backend = makeBackend(store: store)
        let payload = SharedDeck(
            name: "Serbian essentials",
            noteTypeID: "language.serbian.travel",
            schedulerType: "language",
            cards: [SharedCard(
                fields: [
                    "cueRU": "Привет",
                    "cueEN": "Hello",
                    "serbianCyrillic": "Здраво",
                    "serbianLatin": "Zdravo",
                    "pronunciation": "ЗДРА-во",
                    "usage": "Greeting",
                ],
                reverse: true
            )]
        )

        try await backend.publishDeck(DeckPublication(
            deckID: UUID(),
            title: payload.name,
            cardCount: payload.cards.count,
            category: "Languages",
            payload: payload
        ))
    }

    @Test("Study activity uses the authenticated streak RPC")
    func studyActivityUsesAuthenticatedRPC() async throws {
        let store = SocialMemorySessionStore(AuthSession(
            accessToken: "access-token",
            refreshToken: "refresh-token",
            expiresAt: .distantFuture
        ))
        SocialURLProtocol.handler = { request in
            #expect(request.url?.path() == "/rest/v1/rpc/record_study_activity")
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-token")
            let body = Self.jsonObject(request)
            #expect(body["p_reviews_count"] as? Int == 7)
            let day = body["p_activity_date"] as? String
            #expect(day?.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil)
            return .json("")
        }

        try await makeBackend(store: store).recordStudyActivity(
            on: Date(timeIntervalSince1970: 1_786_147_200),
            reviewCount: 7
        )
    }

    private func makeBackend(
        store: any AuthSessionStore = SocialMemorySessionStore()
    ) -> SupabaseSocialBackend {
        let configuration = SocialConfiguration()
        configuration.supabaseURL = URL(string: "https://community.example.com")
        configuration.supabaseAnonKey = "anon-key"
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.protocolClasses = [SocialURLProtocol.self]
        return SupabaseSocialBackend(
            configuration: configuration,
            session: URLSession(configuration: sessionConfiguration),
            ownerKey: "install-owner",
            sessionStore: store
        )
    }

    private static func jsonObject(_ request: URLRequest) -> [String: Any] {
        guard let data = requestBody(request),
              let value = try? JSONSerialization.jsonObject(with: data),
              let object = value as? [String: Any] else {
            return [:]
        }
        return object
    }

    /// URLSession may convert `httpBody` to an input stream before a custom
    /// URLProtocol sees the request. Always open that stream before reading it;
    /// reading an unopened CoreFoundation stream can trap on Darwin.
    private static func requestBody(_ request: URLRequest) -> Data? {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else {
            return nil
        }

        stream.open()
        defer { stream.close() }

        var body = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count > 0 {
                body.append(buffer, count: count)
            } else if count == 0 {
                return body
            } else {
                return nil
            }
        }
    }

    private static let catalogJSON = "[\(catalogRowJSON)]"

    private static let catalogRowJSON = """
    {
      "deck_id":"8a107af4-2802-4c04-9d54-9e2c78a04d24",
      "title":"Serbian essentials",
      "category":"Languages",
      "symbol":"character.bubble.fill",
      "tint_hex":15225722,
      "summary":"Useful Serbian phrases.",
      "card_count":1,
      "author_name":"Ana",
      "share_code":"ABCD2345",
      "published_at":"2026-08-08T12:00:00Z",
      "payload":{
        "formatVersion":2,
        "name":"Serbian essentials",
        "summary":"Useful Serbian phrases.",
        "authorName":"Ana",
        "noteTypeID":"language.serbian.travel",
        "schedulerType":"language",
        "newCardsPerDayLimit":20,
        "reviewsPerDayLimit":0,
        "cards":[{
          "fields":{
            "cueRU":"Привет",
            "cueEN":"Hello",
            "serbianCyrillic":"Здраво",
            "serbianLatin":"Zdravo",
            "pronunciation":"ЗДРА-во",
            "usage":"Greeting"
          },
          "tags":["serbian"],
          "reverse":true
        }],
        "exportedAt":"2026-08-08T12:00:00Z"
      }
    }
    """
}

private final class SocialMemorySessionStore: AuthSessionStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: AuthSession?

    init(_ value: AuthSession? = nil) {
        self.value = value
    }

    func load() throws -> AuthSession? { lock.withLock { value } }
    func save(_ session: AuthSession) throws { lock.withLock { value = session } }
    func clear() throws { lock.withLock { value = nil } }
}

private struct SocialStubResponse: Sendable {
    let statusCode: Int
    let data: Data

    static func json(_ body: String, statusCode: Int = 200) -> SocialStubResponse {
        SocialStubResponse(statusCode: statusCode, data: Data(body.utf8))
    }
}

private final class SocialURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: (@Sendable (URLRequest) -> SocialStubResponse)?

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
