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
            cards: [
                SharedCard(front: "Hello", back: "Zdravo\n[ZDRA-vo]"),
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
@Suite("Sharing backend format validation", .serialized)
struct SharingBackendFormatTests {
    private func makeBackend(payloadJSON: String) -> SupabaseSharingBackend {
        StubURLProtocol.responseBody = Data(payloadJSON.utf8)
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
        [{"payload": {
            "formatVersion": 99,
            "name": "Future deck",
            "noteTypeID": "basic",
            "schedulerType": "sm2",
            "cards": [],
            "exportedAt": "2030-01-01T00:00:00Z"
        }}]
        """)
        await #expect(throws: SharingError.unsupportedFormat(99)) {
            _ = try await backend.fetch(ShareCode(rawValue: "AB23CD4E"))
        }
    }

    @Test("fetch принимает старый payload без authorName")
    func fetchAcceptsLegacyPayload() async throws {
        let backend = makeBackend(payloadJSON: """
        [{"payload": {
            "formatVersion": 1,
            "name": "Legacy deck",
            "noteTypeID": "basic",
            "schedulerType": "sm2",
            "cards": [{"fields": {"front": "Q", "back": "A"}, "tags": []}],
            "exportedAt": "2024-01-01T00:00:00Z"
        }}]
        """)
        let deck = try await backend.fetch(ShareCode(rawValue: "AB23CD4E"))
        #expect(deck.name == "Legacy deck")
        #expect(deck.authorName == nil)
    }
}

/// Стаб сети: любой запрос получает 200 с заданным телом.
final class StubURLProtocol: URLProtocol {
    /// Один writer на suite (.serialized) — гонок нет.
    nonisolated(unsafe) static var responseBody = Data()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.responseBody)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
