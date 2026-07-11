import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Социальный слой через Supabase (PostgREST поверх таблиц `published_decks`,
/// `deck_ratings`, `deck_comments` + RPC `streak_leaderboard`). СКЕЛЕТ:
/// формы запросов боевые, но пока ключи не заданы, каждый вызов честно бросает
/// `.notConfigured` (зеркало SupabaseSharingBackend) — подключение сервера
/// станет заливкой ключей и RLS-политик, без редизайна.
public struct SupabaseSocialBackend: SocialBackend {
    private let configuration: SocialConfiguration
    private let session: URLSession
    /// Стабильный анонимный ключ установки для upsert'а оценок по
    /// (deck_id, owner_key): без него merge-duplicates не по чему матчить,
    /// и каждый тап по звёздам плодил бы новую строку в deck_ratings.
    private let ownerKey: String

    public init(
        configuration: SocialConfiguration = .shared,
        session: URLSession = .shared,
        ownerKey: String? = nil
    ) {
        self.configuration = configuration
        self.session = session
        self.ownerKey = ownerKey ?? Self.installationOwnerKey()
    }

    /// UUID установки: генерируется один раз и персистится в UserDefaults.
    /// Не идентифицирует пользователя — только «одна оценка с установки».
    public static func installationOwnerKey(defaults: UserDefaults = .standard) -> String {
        let key = "recall.social.ownerKey"
        if let existing = defaults.string(forKey: key) { return existing }
        let created = UUID().uuidString
        defaults.set(created, forKey: key)
        return created
    }

    public var isRemote: Bool { true }

    // MARK: Публикация

    public func publishDeck(_ publication: DeckPublication) async throws {
        var request = try makeRequest(path: "/rest/v1/published_decks")
        request.httpMethod = "POST"
        // Повторная публикация обновляет строку (idempotent upsert по deck_id).
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        struct Row: Encodable {
            let deck_id: UUID
            let title: String
            let card_count: Int
            let author_name: String?
            let share_code: String?
            let published_at: Date
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(Row(
            deck_id: publication.deckID,
            title: publication.title,
            card_count: publication.cardCount,
            author_name: publication.authorName,
            share_code: publication.shareCode,
            published_at: publication.publishedAt
        ))
        _ = try await perform(request)
    }

    public func unpublishDeck(deckID: UUID) async throws {
        var request = try makeRequest(path: "/rest/v1/published_decks", queryItems: [
            URLQueryItem(name: "deck_id", value: "eq.\(deckID.uuidString)"),
        ])
        request.httpMethod = "DELETE"
        _ = try await perform(request)
    }

    // MARK: Каталог

    public func catalog() async throws -> [CommunityDeck] {
        var request = try makeRequest(path: "/rest/v1/published_decks", queryItems: [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "order", value: "published_at.desc"),
        ])
        request.httpMethod = "GET"
        _ = try await perform(request)
        // Маппинг строк каталога в CommunityDeck появится вместе с сервером:
        // серверные payload'ы содержат карточки отдельной таблицей.
        throw SocialError.invalidResponse
    }

    public func searchCatalog(_ query: String) async throws -> [CommunityDeck] {
        var request = try makeRequest(path: "/rest/v1/published_decks", queryItems: [
            URLQueryItem(name: "title", value: "ilike.*\(query)*"),
        ])
        request.httpMethod = "GET"
        _ = try await perform(request)
        throw SocialError.invalidResponse
    }

    // MARK: Рейтинги

    public func rate(deckID: String, stars: Int) async throws {
        // Upsert по unique(deck_id, owner_key) — см. SUPABASE_SETUP.md §5:
        // без on_conflict-ключа merge-duplicates вставлял бы дубликат на тап.
        var request = try makeRequest(path: "/rest/v1/deck_ratings", queryItems: [
            URLQueryItem(name: "on_conflict", value: "deck_id,owner_key"),
        ])
        request.httpMethod = "POST"
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        struct Row: Encodable {
            let deck_id: String
            let owner_key: String
            let stars: Int
        }
        request.httpBody = try JSONEncoder().encode(Row(deck_id: deckID, owner_key: ownerKey, stars: stars))
        _ = try await perform(request)
    }

    public func ratingSummary(deckID: String) async throws -> RatingSummary {
        var request = try makeRequest(path: "/rest/v1/deck_ratings", queryItems: [
            URLQueryItem(name: "deck_id", value: "eq.\(deckID)"),
            URLQueryItem(name: "select", value: "stars"),
        ])
        request.httpMethod = "GET"
        let data = try await perform(request)
        struct Row: Decodable { let stars: Int }
        guard let rows = try? JSONDecoder().decode([Row].self, from: data) else {
            throw SocialError.invalidResponse
        }
        let count = rows.count
        let average = count > 0 ? Double(rows.reduce(0) { $0 + $1.stars }) / Double(count) : 0
        return RatingSummary(average: average, count: count, yourStars: nil)
    }

    // MARK: Комментарии

    public func comments(deckID: String) async throws -> [SocialComment] {
        var request = try makeRequest(path: "/rest/v1/deck_comments", queryItems: [
            URLQueryItem(name: "deck_id", value: "eq.\(deckID)"),
            URLQueryItem(name: "order", value: "created_at.desc"),
        ])
        request.httpMethod = "GET"
        let data = try await perform(request)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        struct Row: Decodable {
            let id: UUID
            let deck_id: String
            let author_name: String
            let text: String
            let created_at: Date
        }
        guard let rows = try? decoder.decode([Row].self, from: data) else {
            throw SocialError.invalidResponse
        }
        return rows.map {
            SocialComment(id: $0.id, deckID: $0.deck_id, authorName: $0.author_name,
                          text: $0.text, createdAt: $0.created_at, isMine: false)
        }
    }

    @discardableResult
    public func addComment(deckID: String, text: String) async throws -> SocialComment {
        var request = try makeRequest(path: "/rest/v1/deck_comments")
        request.httpMethod = "POST"
        request.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        struct Row: Encodable {
            let deck_id: String
            let text: String
        }
        request.httpBody = try JSONEncoder().encode(Row(deck_id: deckID, text: text))
        _ = try await perform(request)
        return SocialComment(deckID: deckID, authorName: "You", text: text, isMine: true)
    }

    // MARK: Лидерборд

    public func leaderboard() async throws -> [LeaderboardEntry] {
        var request = try makeRequest(path: "/rest/v1/rpc/streak_leaderboard")
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        let data = try await perform(request)
        struct Row: Decodable {
            let user_id: String
            let display_name: String
            let avatar_emoji: String?
            let streak_days: Int
        }
        guard let rows = try? JSONDecoder().decode([Row].self, from: data) else {
            throw SocialError.invalidResponse
        }
        return rows.map {
            LeaderboardEntry(id: $0.user_id, displayName: $0.display_name,
                             avatarEmoji: $0.avatar_emoji ?? "🎓", streakDays: $0.streak_days)
        }
    }

    // MARK: Внутреннее

    private func makeRequest(path: String, queryItems: [URLQueryItem] = []) throws -> URLRequest {
        guard let base = configuration.supabaseURL, let anonKey = configuration.supabaseAnonKey else {
            throw SocialError.notConfigured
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
        guard let http = response as? HTTPURLResponse else { throw SocialError.invalidResponse }
        guard (200...299).contains(http.statusCode) else {
            let message = String(data: data.prefix(200), encoding: .utf8)
            throw SocialError.http(http.statusCode, message)
        }
        return data
    }
}
