import Foundation
import RecallSharing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Production PostgREST client for the Supabase community schema in
/// `supabase/migrations`. Public reads use the anon key; every mutation uses a
/// refreshed user JWT from the shared Keychain session.
public struct SupabaseSocialBackend: SocialBackend {
    private let configuration: SocialConfiguration
    private let session: URLSession
    private let ownerKey: String
    private let auth: SupabaseAuthBackend

    public init(
        configuration: SocialConfiguration = .shared,
        session: URLSession = .shared,
        ownerKey: String? = nil,
        sessionStore: any AuthSessionStore = KeychainAuthSessionStore()
    ) {
        self.configuration = configuration
        self.session = session
        self.ownerKey = ownerKey ?? Self.installationOwnerKey()
        self.auth = SupabaseAuthBackend(
            configuration: configuration,
            session: session,
            sessionStore: sessionStore
        )
    }

    /// Stable installation ID retained for backward compatibility with early
    /// deployments. Production RLS identifies writes with `auth.uid()`.
    public static func installationOwnerKey(defaults: UserDefaults = .standard) -> String {
        let key = "recall.social.ownerKey"
        if let existing = defaults.string(forKey: key) { return existing }
        let created = UUID().uuidString
        defaults.set(created, forKey: key)
        return created
    }

    public var isRemote: Bool { true }

    // MARK: Publication

    public func publishDeck(_ publication: DeckPublication) async throws {
        try requireConfiguration()
        guard let payload = publication.payload,
              payload.cards.count == publication.cardCount,
              payload.unsupportedFormatVersion == nil else {
            throw SocialError.invalidResponse
        }

        struct Row: Encodable {
            let deck_id: UUID
            let title: String
            let category: String
            let symbol: String
            let tint_hex: UInt32
            let summary: String?
            let card_count: Int
            let author_name: String?
            let share_code: String?
            let payload: SharedDeck
            let published_at: Date
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let body = try encoder.encode(Row(
            deck_id: publication.deckID,
            title: publication.title,
            category: publication.category,
            symbol: publication.symbol,
            tint_hex: publication.tintHex,
            summary: publication.summary ?? payload.summary,
            card_count: publication.cardCount,
            author_name: publication.authorName ?? payload.authorName,
            share_code: publication.shareCode,
            payload: payload,
            published_at: publication.publishedAt
        ))

        _ = try await performAuthenticated(
            path: "/rest/v1/published_decks",
            queryItems: [URLQueryItem(name: "on_conflict", value: "deck_id")],
            method: "POST",
            body: body,
            prefer: "resolution=merge-duplicates,return=minimal"
        )
    }

    public func unpublishDeck(deckID: UUID) async throws {
        try requireConfiguration()
        _ = try await performAuthenticated(
            path: "/rest/v1/published_decks",
            queryItems: [URLQueryItem(name: "deck_id", value: "eq.\(deckID.uuidString)")],
            method: "DELETE"
        )
    }

    // MARK: Catalog

    public func catalog() async throws -> [CommunityDeck] {
        try requireConfiguration()
        var request = try makeRequest(
            path: "/rest/v1/published_decks",
            queryItems: [
                URLQueryItem(
                    name: "select",
                    value: "deck_id,title,category,symbol,tint_hex,summary,card_count,author_name,share_code,payload,published_at"
                ),
                URLQueryItem(name: "order", value: "published_at.desc"),
            ]
        )
        request.httpMethod = "GET"
        let data = try await perform(request)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let result: CatalogRows
        do {
            result = try decoder.decode(CatalogRows.self, from: data)
        } catch {
            throw SocialError.invalidResponse
        }

        let decks = result.rows.compactMap { row -> CommunityDeck? in
            guard row.payload.unsupportedFormatVersion == nil,
                  row.card_count == row.payload.cards.count,
                  row.card_count > 0 else {
                return nil
            }
            var payload = row.payload
            payload.name = row.title
            payload.summary = row.summary ?? payload.summary
            payload.authorName = row.author_name ?? payload.authorName
            return CommunityDeck(
                id: row.deck_id.uuidString.lowercased(),
                category: row.category,
                symbol: row.symbol,
                tintHex: row.tint_hex,
                sharedDeck: payload,
                curated: false
            )
        }
        guard result.elementCount == 0 || !decks.isEmpty else {
            throw SocialError.invalidResponse
        }
        return decks
    }

    public func searchCatalog(_ query: String) async throws -> [CommunityDeck] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        return try await catalog().filter {
            $0.title.localizedStandardContains(term)
                || $0.category.localizedStandardContains(term)
                || $0.summary.localizedStandardContains(term)
                || $0.authorName.localizedStandardContains(term)
        }
    }

    // MARK: Ratings

    public func rate(deckID: String, stars: Int) async throws {
        try requireConfiguration()
        struct Row: Encodable {
            let deck_id: String
            let owner_key: String
            let stars: Int
        }
        let body = try JSONEncoder().encode(Row(
            deck_id: deckID,
            owner_key: ownerKey,
            stars: min(max(stars, 1), 5)
        ))
        _ = try await performAuthenticated(
            path: "/rest/v1/deck_ratings",
            queryItems: [URLQueryItem(name: "on_conflict", value: "deck_id,owner_id")],
            method: "POST",
            body: body,
            prefer: "resolution=merge-duplicates,return=minimal"
        )
    }

    public func ratingSummary(deckID: String) async throws -> RatingSummary {
        try requireConfiguration()
        struct Body: Encodable { let p_deck_id: String }
        struct Row: Decodable {
            let average: Double
            let count: Int
            let your_stars: Int?
        }
        let accessToken = try await optionalAccessToken()
        var request = try makeRequest(
            path: "/rest/v1/rpc/deck_rating_summary",
            accessToken: accessToken
        )
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(Body(p_deck_id: deckID))
        let data = try await perform(request)
        guard let row = try? JSONDecoder().decode([Row].self, from: data).first else {
            throw SocialError.invalidResponse
        }
        return RatingSummary(average: row.average, count: row.count, yourStars: row.your_stars)
    }

    // MARK: Comments

    public func comments(deckID: String) async throws -> [SocialComment] {
        try requireConfiguration()
        let accessToken = try await optionalAccessToken()
        var request = try makeRequest(
            path: "/rest/v1/deck_comments",
            queryItems: [
                URLQueryItem(name: "deck_id", value: "eq.\(deckID)"),
                URLQueryItem(name: "select", value: "id,deck_id,owner_id,author_name,text,created_at"),
                URLQueryItem(name: "order", value: "created_at.desc"),
            ],
            accessToken: accessToken
        )
        request.httpMethod = "GET"
        let data = try await perform(request)
        let rows = try decodeComments(data)
        let currentUserID = accessToken.flatMap(Self.userID)
        return rows.map { $0.socialComment(currentUserID: currentUserID) }
    }

    @discardableResult
    public func addComment(deckID: String, text: String) async throws -> SocialComment {
        try requireConfiguration()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 2_000 else {
            throw SocialError.invalidResponse
        }
        struct Row: Encodable {
            let deck_id: String
            let text: String
        }
        let data = try await performAuthenticated(
            path: "/rest/v1/deck_comments",
            method: "POST",
            body: try JSONEncoder().encode(Row(deck_id: deckID, text: trimmed)),
            prefer: "return=representation"
        )
        guard let row = try decodeComments(data).first else {
            throw SocialError.invalidResponse
        }
        return row.socialComment(currentUserID: row.owner_id)
    }

    // MARK: Leaderboard

    public func recordStudyActivity(on date: Date, reviewCount: Int) async throws {
        try requireConfiguration()
        guard reviewCount > 0 else { return }

        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        guard let year = components.year,
              let month = components.month,
              let day = components.day else {
            throw SocialError.invalidResponse
        }
        struct Body: Encodable {
            let p_activity_date: String
            let p_reviews_count: Int
        }
        let body = try JSONEncoder().encode(Body(
            p_activity_date: String(format: "%04d-%02d-%02d", year, month, day),
            p_reviews_count: min(reviewCount, 10_000)
        ))
        _ = try await performAuthenticated(
            path: "/rest/v1/rpc/record_study_activity",
            method: "POST",
            body: body
        )
    }

    public func leaderboard() async throws -> [LeaderboardEntry] {
        try requireConfiguration()
        let accessToken = try await optionalAccessToken()
        var request = try makeRequest(
            path: "/rest/v1/rpc/streak_leaderboard",
            accessToken: accessToken
        )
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
        let currentUserID = accessToken.flatMap(Self.userID)?.uuidString.lowercased()
        return rows.map {
            LeaderboardEntry(
                id: $0.user_id,
                displayName: $0.display_name,
                avatarEmoji: $0.avatar_emoji ?? "🎓",
                streakDays: $0.streak_days,
                isYou: $0.user_id.lowercased() == currentUserID
            )
        }
    }

    // MARK: Transport

    private func requireConfiguration() throws {
        guard configuration.isConfigured else {
            throw SocialError.notConfigured
        }
    }

    private func performAuthenticated(
        path: String,
        queryItems: [URLQueryItem] = [],
        method: String,
        body: Data? = nil,
        prefer: String? = nil
    ) async throws -> Data {
        var token = try await auth.validAccessToken()
        do {
            return try await send(
                path: path,
                queryItems: queryItems,
                method: method,
                body: body,
                prefer: prefer,
                accessToken: token
            )
        } catch SocialError.http(401, _) {
            token = try await auth.validAccessToken(forceRefresh: true)
            return try await send(
                path: path,
                queryItems: queryItems,
                method: method,
                body: body,
                prefer: prefer,
                accessToken: token
            )
        }
    }

    private func send(
        path: String,
        queryItems: [URLQueryItem],
        method: String,
        body: Data?,
        prefer: String?,
        accessToken: String
    ) async throws -> Data {
        var request = try makeRequest(
            path: path,
            queryItems: queryItems,
            accessToken: accessToken
        )
        request.httpMethod = method
        request.httpBody = body
        if let prefer {
            request.setValue(prefer, forHTTPHeaderField: "Prefer")
        }
        return try await perform(request)
    }

    private func optionalAccessToken() async throws -> String? {
        do {
            return try await auth.validAccessToken()
        } catch SocialError.notSignedIn {
            return nil
        }
    }

    private func makeRequest(
        path: String,
        queryItems: [URLQueryItem] = [],
        accessToken: String? = nil
    ) throws -> URLRequest {
        guard let base = configuration.supabaseURL,
              let anonKey = configuration.supabaseAnonKey else {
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
        guard let http = response as? HTTPURLResponse else {
            throw SocialError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let message = String(data: data.prefix(200), encoding: .utf8)
            throw SocialError.http(http.statusCode, message)
        }
        return data
    }

    // MARK: DTOs

    private struct CatalogRows: Decodable {
        let rows: [CatalogRow]
        let elementCount: Int

        init(from decoder: Decoder) throws {
            var container = try decoder.unkeyedContainer()
            var rows: [CatalogRow] = []
            var elementCount = 0

            while !container.isAtEnd {
                let rowDecoder = try container.superDecoder()
                elementCount += 1
                if let row = try? CatalogRow(from: rowDecoder) {
                    rows.append(row)
                }
            }

            self.rows = rows
            self.elementCount = elementCount
        }
    }

    private struct CatalogRow: Decodable {
        let deck_id: UUID
        let title: String
        let category: String
        let symbol: String
        let tint_hex: UInt32
        let summary: String?
        let card_count: Int
        let author_name: String?
        let share_code: String?
        let payload: SharedDeck
        let published_at: Date
    }

    private struct CommentRow: Decodable {
        let id: UUID
        let deck_id: String
        let owner_id: UUID
        let author_name: String
        let text: String
        let created_at: Date

        func socialComment(currentUserID: UUID?) -> SocialComment {
            SocialComment(
                id: id,
                deckID: deck_id,
                authorName: author_name,
                text: text,
                createdAt: created_at,
                isMine: owner_id == currentUserID
            )
        }
    }

    private func decodeComments(_ data: Data) throws -> [CommentRow] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode([CommentRow].self, from: data)
        } catch {
            throw SocialError.invalidResponse
        }
    }

    /// JWT signature validation remains the server's job. The locally stored,
    /// server-issued token's `sub` is decoded only to mark the current user's
    /// own comments/leaderboard row in the UI.
    private static func userID(from accessToken: String) -> UUID? {
        let parts = accessToken.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let subject = object["sub"] as? String else {
            return nil
        }
        return UUID(uuidString: subject)
    }
}
