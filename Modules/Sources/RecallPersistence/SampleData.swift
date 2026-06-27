import Foundation
import SwiftData
import RecallCore

/// Демо-данные для SwiftUI-превью и тестов. Воспроизводит колоду из референса.
public enum SampleData {
    @MainActor
    public static func seed(into context: ModelContext) {
        NoteTypeRegistry.shared.registerBuiltins()

        let deck = Deck(
            name: "Сербский — базовые фразы",
            schedulerType: .sm2,
            schedulerConfig: SchedulerConfig(),
            noteTypeID: .languageTriple,
            newCardsPerDayLimit: 10
        )
        context.insert(deck)

        let cards: [(String, String, String, String)] = [
            ("Офигенно / Топчик (сленг)", "Врх! / Топ!", "Vrh! / Top!", "[Врх! / Топ!]"),
            ("Мне пора идти", "Морам да идем", "Moram da idem", "[МО́рам да И́дэм]"),
            ("Увидимся позже!", "Видимо се касније!", "Vidimo se kasnije!", "[ВИ́димо сэ ка́снийэ!]"),
            ("Спасибо большое", "Хвала пуно", "Hvala puno", "[Хва́ла пу́но]"),
            ("Доброе утро", "Добро јутро", "Dobro jutro", "[До́бро ю́тро]"),
        ]

        for (meaning, scriptA, scriptB, pron) in cards {
            let card = Card(
                noteTypeID: .languageTriple,
                fieldValues: [
                    "meaning": .text(meaning),
                    "scriptA": .text(scriptA),
                    "scriptB": .text(scriptB),
                    "pronunciation": .text(pron),
                ]
            )
            card.deck = deck
            context.insert(card)
            let rs = ReviewState(direction: .forward, deckID: deck.id, snapshot: ReviewStateSnapshot(dueDate: .now))
            rs.card = card
            context.insert(rs)
        }

        let basic = Deck(name: "English Idioms", noteTypeID: .basic, newCardsPerDayLimit: 20)
        context.insert(basic)
        for (front, back) in [("Break the ice", "Растопить лёд / начать разговор"), ("Hit the books", "Засесть за учёбу")] {
            let card = Card(noteTypeID: .basic, fieldValues: ["front": .text(front), "back": .text(back)])
            card.deck = basic
            context.insert(card)
            let rs = ReviewState(direction: .forward, deckID: basic.id, snapshot: ReviewStateSnapshot(dueDate: .now))
            rs.card = card
            context.insert(rs)
        }

        try? context.save()
    }
}
