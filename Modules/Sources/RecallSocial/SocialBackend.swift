import Foundation

/// Контракт социального слоя: публикация колод, каталог, рейтинги,
/// комментарии, лидерборд. Сейчас за ним локальные реализации поверх
/// SwiftData; позже — Supabase. UI не различает их по типу.
public protocol SocialBackend: Sendable {
    /// true — данные живут на сервере; false — только на этом устройстве.
    /// UI по этому флагу показывает честные пометки «visible only to you».
    var isRemote: Bool { get }

    // MARK: Публикация

    /// Публикует колоду в библиотеку (создаёт/обновляет запись каталога).
    func publishDeck(_ publication: DeckPublication) async throws

    /// Снимает колоду с публикации.
    func unpublishDeck(deckID: UUID) async throws

    // MARK: Каталог

    /// Список колод каталога.
    func catalog() async throws -> [CommunityDeck]

    /// Поиск по каталогу (название/категория/описание).
    func searchCatalog(_ query: String) async throws -> [CommunityDeck]

    // MARK: Рейтинги

    /// Ставит/обновляет оценку колоды каталога (1...5).
    func rate(deckID: String, stars: Int) async throws

    /// Сводка рейтинга колоды, включая оценку текущего пользователя.
    func ratingSummary(deckID: String) async throws -> RatingSummary

    // MARK: Комментарии

    func comments(deckID: String) async throws -> [SocialComment]

    @discardableResult
    func addComment(deckID: String, text: String) async throws -> SocialComment

    // MARK: Лидерборд

    /// Records successful reviews for the signed-in user's calendar day.
    /// Local backends derive activity from ReviewLog; remote backends persist
    /// the aggregate used by the community streak leaderboard.
    func recordStudyActivity(on date: Date, reviewCount: Int) async throws

    /// Лидерборд стриков, по убыванию. Локальная реализация возвращает
    /// стрик пользователя среди помеченных сэмплов (isSample == true).
    func leaderboard() async throws -> [LeaderboardEntry]
}
