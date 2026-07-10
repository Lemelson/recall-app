import Foundation
import SwiftData

/// Оценка колоды каталога текущим пользователем. `deckID` — строковый id
/// каталога сообщества (не UUID локальной колоды). Пока сервера нет, это
/// единственная оценка колоды — UI честно подписывает её «visible only to you».
@Model
public final class DeckRating {
    #Index<DeckRating>([\.deckID])

    public var id: UUID = UUID()
    public var deckID: String = ""
    public var stars: Int = 0
    public var updatedAt: Date = Date.now

    public init(deckID: String, stars: Int, updatedAt: Date = .now) {
        self.deckID = deckID
        self.stars = stars
        self.updatedAt = updatedAt
    }
}

/// Комментарий к колоде каталога. До запуска сервера все строки локальные
/// (`isMine == true` у собственных) — UI подписывает их честно.
@Model
public final class DeckComment {
    #Index<DeckComment>([\.deckID, \.createdAt])

    public var id: UUID = UUID()
    public var deckID: String = ""
    public var authorName: String = ""
    public var text: String = ""
    public var createdAt: Date = Date.now
    public var isMine: Bool = true

    public init(deckID: String, authorName: String, text: String, createdAt: Date = .now, isMine: Bool = true) {
        self.deckID = deckID
        self.authorName = authorName
        self.text = text
        self.createdAt = createdAt
        self.isMine = isMine
    }
}

/// Запись о публикации собственной колоды. Локальная бухгалтерия каталога:
/// без сервера видна только владельцу; никаких выдуманных скачиваний/метрик.
@Model
public final class PublishedDeckRecord {
    #Index<PublishedDeckRecord>([\.deckID])

    public var id: UUID = UUID()
    /// UUID локальной колоды (Deck.id).
    public var deckID: UUID = UUID()
    public var title: String = ""
    public var cardCount: Int = 0
    public var publishedAt: Date = Date.now
    /// Код обмена, если community-бэкенд был сконфигурирован при публикации.
    public var shareCode: String?

    public init(deckID: UUID, title: String, cardCount: Int, publishedAt: Date = .now, shareCode: String? = nil) {
        self.deckID = deckID
        self.title = title
        self.cardCount = cardCount
        self.publishedAt = publishedAt
        self.shareCode = shareCode
    }
}
