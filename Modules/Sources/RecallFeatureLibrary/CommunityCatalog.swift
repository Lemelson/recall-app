import SwiftUI
import RecallDesignSystem

/// Карточка колоды в библиотеке сообщества. Пока — offline-каталог-заглушка;
/// форма значения совпадает с будущим серверным DTO (id/rating/studiers/cardCount),
/// поэтому переход на сеть не затронет UI.
public struct CommunityDeck: Identifiable, Sendable, Hashable {
    public let id: String
    public let title: String
    public let category: String
    public let rating: Double
    public let studiers: Int
    public let cardCount: Int
    public let symbol: String
    public let tintHex: UInt32
    public let summary: String

    public init(id: String, title: String, category: String, rating: Double, studiers: Int,
                cardCount: Int, symbol: String, tintHex: UInt32, summary: String) {
        self.id = id
        self.title = title
        self.category = category
        self.rating = rating
        self.studiers = studiers
        self.cardCount = cardCount
        self.symbol = symbol
        self.tintHex = tintHex
        self.summary = summary
    }

    public var tint: Color { Color(hex: tintHex) }
}

/// Категория с цветом-акцентом для чипов.
public struct CommunityCategory: Identifiable, Sendable, Hashable {
    public let id: String          // совпадает с CommunityDeck.category
    public let title: String
    public let symbol: String
    public let tintHex: UInt32
    public var tint: Color { Color(hex: tintHex) }
}

/// Offline-витрина-заглушка. Заменяется сетевым источником в фазе 3 без правок UI.
public enum CommunityCatalog {
    public static let categories: [CommunityCategory] = [
        CommunityCategory(id: "Law", title: "Law", symbol: "scalemass", tintHex: 0x6C5CE7),
        CommunityCategory(id: "Geography", title: "Geography", symbol: "globe.europe.africa.fill", tintHex: 0x2ECC71),
        CommunityCategory(id: "Math", title: "Math", symbol: "function", tintHex: 0xB14CE0),
        CommunityCategory(id: "Anatomy", title: "Anatomy", symbol: "lungs.fill", tintHex: 0x3C7DFF),
        CommunityCategory(id: "Languages", title: "Languages", symbol: "character.bubble.fill", tintHex: 0xE8537A),
        CommunityCategory(id: "Medicine", title: "Medicine", symbol: "cross.case.fill", tintHex: 0x1FA2A6),
    ]

    public static let decks: [CommunityDeck] = [
        CommunityDeck(id: "eng-regex", title: "English Regular Expressions", category: "Languages",
                      rating: 4.8, studiers: 754, cardCount: 598, symbol: "character.bubble.fill", tintHex: 0xE8537A,
                      summary: "Master the most common English expressions and idioms used in everyday conversation."),
        CommunityDeck(id: "mcat", title: "MCAT Milestones", category: "Medicine",
                      rating: 4.9, studiers: 300, cardCount: 2884, symbol: "cross.case.fill", tintHex: 0x3C7DFF,
                      summary: "A comprehensive MCAT prep deck covering biology, chemistry, physics and psychology."),
        CommunityDeck(id: "crim-law", title: "Criminal Law", category: "Law",
                      rating: 4.4, studiers: 31, cardCount: 79, symbol: "scalemass", tintHex: 0x6C5CE7,
                      summary: "Core principles of criminal law: actus reus, mens rea, defences and landmark cases."),
        CommunityDeck(id: "family-law", title: "Family Law (Bar Exam)", category: "Law",
                      rating: 4.3, studiers: 13, cardCount: 39, symbol: "scalemass", tintHex: 0x6C5CE7,
                      summary: "Bar-exam focused family law: marriage, divorce, custody and support."),
        CommunityDeck(id: "cn-grammar", title: "Chinese Grammar Wiki", category: "Languages",
                      rating: 4.5, studiers: 15, cardCount: 320, symbol: "character.book.closed.fill", tintHex: 0xE8537A,
                      summary: "Grammar points from the Chinese Grammar Wiki, structured for spaced repetition."),
        CommunityDeck(id: "cn-hsk", title: "Chinese HSK Words, 3000", category: "Languages",
                      rating: 4.9, studiers: 122, cardCount: 3000, symbol: "character.book.closed.fill", tintHex: 0xE8537A,
                      summary: "The full HSK vocabulary list — 3000 words with pinyin and translations."),
        CommunityDeck(id: "world-capitals", title: "World Capitals", category: "Geography",
                      rating: 4.7, studiers: 988, cardCount: 195, symbol: "globe.europe.africa.fill", tintHex: 0x2ECC71,
                      summary: "Every country and its capital — a classic geography refresher."),
        CommunityDeck(id: "calc-1", title: "Calculus I Essentials", category: "Math",
                      rating: 4.6, studiers: 210, cardCount: 240, symbol: "function", tintHex: 0xB14CE0,
                      summary: "Limits, derivatives and integrals — the essentials of a first calculus course."),
        CommunityDeck(id: "anatomy-101", title: "Human Anatomy 101", category: "Anatomy",
                      rating: 4.8, studiers: 540, cardCount: 670, symbol: "lungs.fill", tintHex: 0x3C7DFF,
                      summary: "Systems of the human body: skeletal, muscular, nervous and more."),
    ]

    /// Популярные — по числу изучающих.
    public static var popular: [CommunityDeck] {
        decks.sorted { $0.studiers > $1.studiers }
    }

    public static func decks(in category: String) -> [CommunityDeck] {
        decks.filter { $0.category == category }
    }

    public static func search(_ query: String) -> [CommunityDeck] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        return decks.filter { $0.title.lowercased().contains(q) || $0.category.lowercased().contains(q) }
    }
}

extension Color {
    /// Инициализация из 0xRRGGBB (для каталога-заглушки).
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
