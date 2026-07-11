import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Шаринг колод через Supabase (PostgREST поверх таблицы `shared_decks`).
///
/// Работает без аккаунтов: публикация — анонимная вставка строки с коротким кодом,
/// получение — RPC `fetch_shared_deck` по точному коду. Прямой select для anon
/// отозван (иначе `using (true)` позволял бы листать все колоды; см. SUPABASE_SETUP.md).
/// Ключи (`SUPABASE_URL` / `SUPABASE_ANON_KEY`) приходят из `SharingConfiguration`;
/// пока они не заданы, `isConfigured == false` и UI предлагает файловый шаринг.
public struct SupabaseSharingBackend: SharingBackend {
    private let configuration: SharingConfiguration
    private let session: URLSession
    private let table = "shared_decks"

    public init(configuration: SharingConfiguration = .shared, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    public var isConfigured: Bool { configuration.isConfigured }

    public func publish(_ deck: SharedDeck) async throws -> ShareCode {
        // Коллизия кода (unique violation) крайне маловероятна, но дёшево ретраится.
        var lastError: Error = SharingError.invalidResponse
        for _ in 0..<3 {
            let code = ShareCode.generate()
            do {
                try await insert(deck, code: code)
                return code
            } catch SharingError.http(409, let message) {
                lastError = SharingError.http(409, message)
                continue
            }
        }
        throw lastError
    }

    public func fetch(_ code: ShareCode) async throws -> SharedDeck {
        // Чтение — ТОЛЬКО через security definer RPC (прямой select для anon
        // отозван): сервер отдаёт ровно один payload по точному коду,
        // перечислить чужие колоды по анонимному ключу нельзя.
        var request = try makeRequest(path: "/rest/v1/rpc/fetch_shared_deck")
        request.httpMethod = "POST"
        struct Params: Encodable { let p_code: String }
        request.httpBody = try JSONEncoder().encode(Params(p_code: code.rawValue))

        let data = try await perform(request)
        // RPC возвращает jsonb payload напрямую; JSON `null` — кода нет.
        guard let body = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) else {
            throw SharingError.invalidResponse
        }
        if body.isEmpty || body == "null" {
            throw SharingError.codeNotFound
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let payload = try? decoder.decode(SharedDeck.self, from: data) else {
            throw SharingError.invalidResponse
        }
        // Общая с файловым кодеком проверка версии: колода из будущего формата
        // отклоняется внятной ошибкой, а не устанавливается наполовину.
        if let version = payload.unsupportedFormatVersion {
            throw SharingError.unsupportedFormat(version)
        }
        return payload
    }

    // MARK: Внутреннее

    private func insert(_ deck: SharedDeck, code: ShareCode) async throws {
        var request = try makeRequest(path: "/rest/v1/\(table)")
        request.httpMethod = "POST"
        request.setValue("return=minimal", forHTTPHeaderField: "Prefer")

        struct InsertRow: Encodable {
            let code: String
            let title: String
            let card_count: Int
            let payload: SharedDeck
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(
            InsertRow(code: code.rawValue, title: deck.name, card_count: deck.cards.count, payload: deck)
        )
        _ = try await perform(request)
    }

    private func makeRequest(path: String, queryItems: [URLQueryItem] = []) throws -> URLRequest {
        guard let base = configuration.supabaseURL, let anonKey = configuration.supabaseAnonKey else {
            throw SharingError.notConfigured
        }
        var components = URLComponents(url: base.appending(path: path), resolvingAgainstBaseURL: false)!
        if !queryItems.isEmpty { components.queryItems = queryItems }
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 30
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw SharingError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            let message = String(data: data.prefix(200), encoding: .utf8)
            throw SharingError.http(http.statusCode, message)
        }
        return data
    }
}
