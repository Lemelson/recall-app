import Testing
import Foundation
@testable import RecallSharing

@Suite("RecallDeck file codec")
struct RecallDeckFileTests {
    private var sample: SharedDeck {
        SharedDeck(
            name: "Serbian basics",
            summary: "Travel phrases",
            noteTypeID: "basic",
            schedulerType: "language",
            newCardsPerDayLimit: 10,
            reviewsPerDayLimit: 100,
            cards: [
                SharedCard(front: "Hello", back: "Zdravo\n[ZDRA-vo]", reverse: true),
                SharedCard(fields: ["front": "Thanks", "back": "Hvala"], tags: ["phrases"]),
            ],
            exportedAt: Date(timeIntervalSince1970: 1_000_000)
        )
    }

    @Test("Round-trip: encode → decode сохраняет колоду без потерь")
    func roundTrip() throws {
        let data = try RecallDeckFile.encode(sample)
        let decoded = try RecallDeckFile.decode(data)
        #expect(decoded == sample)
    }

    @Test("Файл из будущей версии формата отклоняется с внятной ошибкой")
    func futureVersionRejected() throws {
        var future = sample
        future.formatVersion = 99
        let data = try RecallDeckFile.encode(future)
        #expect(throws: RecallDeckFile.FileError.self) { try RecallDeckFile.decode(data) }
    }

    @Test("Мусор на входе — ошибка corrupted, а не крэш")
    func corruptedInput() {
        #expect(throws: RecallDeckFile.FileError.self) {
            try RecallDeckFile.decode(Data("not a deck".utf8))
        }
    }

    @Test("Старый payload БЕЗ authorName декодируется (совместимость не сломана)")
    func legacyPayloadWithoutAuthorDecodes() throws {
        // Дословный формат старых экспортов: ключа authorName не существует.
        let legacy = Data("""
        {
          "formatVersion": 1,
          "name": "Old deck",
          "noteTypeID": "basic",
          "schedulerType": "sm2",
          "cards": [{"fields": {"front": "Q", "back": "A"}, "tags": []}],
          "exportedAt": "2024-01-01T00:00:00Z"
        }
        """.utf8)
        let deck = try RecallDeckFile.decode(legacy)
        #expect(deck.name == "Old deck")
        #expect(deck.authorName == nil)
        #expect(deck.cards.count == 1)
        #expect(deck.cards[0].reverse == nil)
    }

    @Test("authorName переживает encode → decode")
    func authorRoundTrip() throws {
        var deck = sample
        deck.authorName = "Maria"
        let decoded = try RecallDeckFile.decode(try RecallDeckFile.encode(deck))
        #expect(decoded.authorName == "Maria")
    }

    @Test("Имя файла безопасно для файловой системы")
    func safeFileName() {
        var deck = sample
        deck.name = "A/B: C? *D*"
        #expect(RecallDeckFile.fileName(for: deck) == "AB C D.recalldeck")
        deck.name = "   "
        #expect(RecallDeckFile.fileName(for: deck) == "Deck.recalldeck")
    }
}

@Suite("Share codes")
struct ShareCodeTests {
    @Test("Генерация: 8 символов из безопасного алфавита")
    func generation() {
        for _ in 0..<50 {
            let code = ShareCode.generate()
            #expect(code.rawValue.count == ShareCode.length)
            #expect(code.rawValue.allSatisfy { ShareCode.alphabet.contains($0) })
            #expect(code.isPlausible)
        }
    }

    @Test("Ввод пользователя нормализуется: регистр, пробелы, дефисы")
    func userInputNormalisation() {
        let code = ShareCode(userInput: " ab2-3cd4 ef ")
        #expect(code.rawValue == "AB23CD4EF".filter { ShareCode.alphabet.contains($0) })
        #expect(ShareCode(userInput: "ab23cd4e").rawValue == "AB23CD4E")
        #expect(ShareCode(userInput: "ab23cd4e").isPlausible)
        #expect(!ShareCode(userInput: "abc").isPlausible)
    }

    @Test("Бэкенд без конфигурации честно сообщает notConfigured")
    func unconfiguredBackend() async {
        let config = SharingConfiguration()
        let backend = SupabaseSharingBackend(configuration: config)
        #expect(!backend.isConfigured)
        await #expect(throws: SharingError.notConfigured) {
            _ = try await backend.fetch(ShareCode(rawValue: "AB23CD4E"))
        }
    }
}

// Проверка версии формата — общая для файла и сервера: fetch тоже обязан
// отклонять payload из будущего формата (стаб сети через URLProtocol).
// fetch ходит в RPC fetch_shared_deck (POST), который возвращает jsonb
// payload напрямую — прямой select для anon отозван (см. SUPABASE_SETUP.md §2).
@Suite("Sharing backend format validation", .serialized)
struct SharingBackendFormatTests {
    private func makeBackend(payloadJSON: String) -> SupabaseSharingBackend {
        StubURLProtocol.responseBody = Data(payloadJSON.utf8)
        StubURLProtocol.lastRequest = nil
        let config = SharingConfiguration()
        config.supabaseURL = URL(string: "https://stub.supabase.co")
        config.supabaseAnonKey = "stub-key"
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.protocolClasses = [StubURLProtocol.self]
        return SupabaseSharingBackend(configuration: config, session: URLSession(configuration: sessionConfig))
    }

    @Test("fetch отклоняет payload будущей версии формата")
    func fetchRejectsFutureVersion() async {
        let backend = makeBackend(payloadJSON: """
        {
            "formatVersion": 99,
            "name": "Future deck",
            "noteTypeID": "basic",
            "schedulerType": "sm2",
            "cards": [],
            "exportedAt": "2030-01-01T00:00:00Z"
        }
        """)
        await #expect(throws: SharingError.unsupportedFormat(99)) {
            _ = try await backend.fetch(ShareCode(rawValue: "AB23CD4E"))
        }
    }

    @Test("fetch принимает старый payload без authorName и идёт через RPC")
    func fetchAcceptsLegacyPayload() async throws {
        let backend = makeBackend(payloadJSON: """
        {
            "formatVersion": 1,
            "name": "Legacy deck",
            "noteTypeID": "basic",
            "schedulerType": "sm2",
            "cards": [{"fields": {"front": "Q", "back": "A"}, "tags": []}],
            "exportedAt": "2024-01-01T00:00:00Z"
        }
        """)
        let deck = try await backend.fetch(ShareCode(rawValue: "AB23CD4E"))
        #expect(deck.name == "Legacy deck")
        #expect(deck.authorName == nil)
        // Форма запроса: POST на RPC, не GET-select по таблице (листинга нет).
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.path() == "/rest/v1/rpc/fetch_shared_deck")
    }

    @Test("RPC отвечает null — codeNotFound, а не крэш декодера")
    func fetchMapsNullToCodeNotFound() async {
        let backend = makeBackend(payloadJSON: "null")
        await #expect(throws: SharingError.codeNotFound) {
            _ = try await backend.fetch(ShareCode(rawValue: "AB23CD4E"))
        }
    }
}

@Suite("Authenticated sharing writes", .serialized)
struct AuthenticatedSharingWriteTests {
    @Test("Publishing a code never falls back to the anonymous key")
    func publishingRequiresAuthenticatedSession() async {
        let backend = makeBackend(tokenProvider: nil)

        await #expect(throws: SharingError.authenticationRequired) {
            _ = try await backend.publish(Self.sampleDeck)
        }
        #expect(AuthenticatedSharingURLProtocol.requests.isEmpty)
    }

    @Test("Publishing uses the user JWT and refreshes once after 401")
    func publishingUsesAndRefreshesJWT() async throws {
        let provider = StubSharingTokenProvider(tokens: ["expired-jwt", "fresh-jwt"])
        let backend = makeBackend(tokenProvider: provider)
        AuthenticatedSharingURLProtocol.responses = [
            (401, Data(#"{"message":"expired"}"#.utf8)),
            (201, Data()),
        ]

        let code = try await backend.publish(Self.sampleDeck)

        #expect(code.isPlausible)
        #expect(AuthenticatedSharingURLProtocol.requests.count == 2)
        #expect(
            AuthenticatedSharingURLProtocol.requests[0]
                .value(forHTTPHeaderField: "Authorization") == "Bearer expired-jwt"
        )
        #expect(
            AuthenticatedSharingURLProtocol.requests[1]
                .value(forHTTPHeaderField: "Authorization") == "Bearer fresh-jwt"
        )
        #expect(await provider.forceRefreshValues() == [false, true])
    }

    private func makeBackend(
        tokenProvider: (any SharingAccessTokenProvider)?
    ) -> SupabaseSharingBackend {
        AuthenticatedSharingURLProtocol.requests = []
        AuthenticatedSharingURLProtocol.responses = [(201, Data())]
        let config = SharingConfiguration()
        config.supabaseURL = URL(string: "https://sharing.example.com")
        config.supabaseAnonKey = "anon-key"
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.protocolClasses = [AuthenticatedSharingURLProtocol.self]
        return SupabaseSharingBackend(
            configuration: config,
            session: URLSession(configuration: sessionConfig),
            accessTokenProvider: tokenProvider
        )
    }

    private static let sampleDeck = SharedDeck(
        name: "Serbian",
        noteTypeID: "basic",
        schedulerType: "language",
        cards: [SharedCard(front: "Привет", back: "Здраво")]
    )
}

// Finding I: плейсхолдеры из Secrets.local.xcconfig.example не должны
// «конфигурировать» шаринг против несуществующего проекта.
@Suite("Sharing configuration placeholder rejection")
struct SharingConfigurationPlaceholderTests {
    @Test("Значения-плейсхолдеры («your-…») игнорируются")
    func placeholdersRejected() {
        let config = SharingConfiguration()
        config.loadFromBundle(StubInfoBundle.make([
            "SUPABASE_URL": "https://your-project-ref.supabase.co",
            "SUPABASE_ANON_KEY": "your-anon-public-key",
        ]))
        #expect(config.supabaseURL == nil)
        #expect(config.supabaseAnonKey == nil)
        #expect(!config.isConfigured)
    }

    @Test("Реальные значения проходят")
    func realValuesAccepted() {
        let config = SharingConfiguration()
        config.loadFromBundle(StubInfoBundle.make([
            "SUPABASE_URL": "https://abcd1234.supabase.co",
            "SUPABASE_ANON_KEY": "eyJhbGciOiJIUzI1NiIs",
        ]))
        #expect(config.supabaseURL?.host() == "abcd1234.supabase.co")
        #expect(config.isConfigured)
    }

    @Test("Небезопасные и локальные URL не включают шаринг")
    func insecureAndLocalURLsRejected() {
        for value in [
            "http://abcd1234.supabase.co",
            "file:///tmp/supabase",
            "custom://abcd1234.supabase.co",
            "https://localhost",
            "https://127.0.0.1",
            "https://[::1]",
        ] {
            let config = SharingConfiguration()
            config.loadFromBundle(StubInfoBundle.make([
                "SUPABASE_URL": value,
                "SUPABASE_ANON_KEY": "eyJhbGciOiJIUzI1NiIs",
            ]))
            #expect(config.supabaseURL == nil, "Accepted unsafe Supabase URL: \(value)")
            #expect(!config.isConfigured)
        }
    }

    @Test("Публичный setter также отклоняет небезопасный URL")
    func directUnsafeURLAssignmentRejected() {
        let config = SharingConfiguration()
        config.supabaseURL = URL(string: "http://abcd1234.supabase.co")
        config.supabaseAnonKey = "eyJhbGciOiJIUzI1NiIs"

        #expect(config.supabaseURL == nil)
        #expect(!config.isConfigured)
    }
}

/// Bundle-стаб: отдаёт «Info.plist»-значения из словаря.
private final class StubInfoBundle: Bundle, @unchecked Sendable {
    // Свой designated init у сабкласса Bundle отключил бы унаследованный init(path:),
    // в который делегирует init(url:) — поэтому значения задаются после создания.
    var values: [String: String] = [:]
    override func object(forInfoDictionaryKey key: String) -> Any? { values[key] }
    static func make(_ values: [String: String]) -> StubInfoBundle {
        // Путь должен быть уникальным: для уже известного пути NSBundle вернёт
        // закэшированный экземпляр (Bundle.main), минуя сабкласс.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let bundle = StubInfoBundle(path: dir.path)!
        bundle.values = values
        return bundle
    }
}

/// Стаб сети: любой запрос получает 200 с заданным телом.
final class StubURLProtocol: URLProtocol {
    /// Один writer на suite (.serialized) — гонок нет.
    nonisolated(unsafe) static var responseBody = Data()
    /// Последний перехваченный запрос — для проверки формы (метод/путь).
    nonisolated(unsafe) static var lastRequest: URLRequest?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.responseBody)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private actor StubSharingTokenProvider: SharingAccessTokenProvider {
    private var tokens: [String]
    private var refreshes: [Bool] = []

    init(tokens: [String]) {
        self.tokens = tokens
    }

    func validAccessToken(forceRefresh: Bool) async throws -> String {
        refreshes.append(forceRefresh)
        guard !tokens.isEmpty else {
            throw SharingError.authenticationRequired
        }
        return tokens.removeFirst()
    }

    func forceRefreshValues() -> [Bool] {
        refreshes
    }
}

private final class AuthenticatedSharingURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responses: [(Int, Data)] = []
    nonisolated(unsafe) static var requests: [URLRequest] = []

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.requests.append(request)
        let next = Self.responses.isEmpty ? (500, Data()) : Self.responses.removeFirst()
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: next.0,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: next.1)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
