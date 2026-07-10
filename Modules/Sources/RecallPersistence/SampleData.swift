import Foundation
import SwiftData
import RecallCore

/// Демо-данные для SwiftUI-превью и тестов. Воспроизводит колоду из референса
/// и добавляет историю повторений, чтобы превью Progress/деталок были живыми.
/// Схема V3: настройки и прогресс сидируются явно.
public enum SampleData {
    @MainActor
    public static func seed(into context: ModelContext) {
        NoteTypeRegistry.shared.registerBuiltins()

        context.insert(UserSettings())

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

        var serbianStates: [ReviewState] = []
        for (meaning, scriptA, scriptB, pron) in cards {
            let card = Card(
                noteTypeID: .languageTriple,
                fieldValues: [
                    "meaning": .text(meaning),
                    "scriptA": .text(scriptA),
                    "scriptB": .text(scriptB),
                    "pronunciation": .text(pron),
                ],
                tags: ["serbian"]
            )
            card.deck = deck
            context.insert(card)
            let rs = ReviewState(direction: .forward, deckID: deck.id, snapshot: ReviewStateSnapshot(dueDate: .now))
            rs.card = card
            context.insert(rs)
            serbianStates.append(rs)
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

        seedHistory(into: context, deck: deck, states: serbianStates)

        try? context.save()
    }

    /// История повторений за последние ~3 недели: питает теплокарту, стрик,
    /// разбивку ответов и прогноз в превью. Паттерн детерминированный —
    /// превью стабильны от запуска к запуску.
    @MainActor
    private static func seedHistory(into context: ModelContext, deck: Deck, states: [ReviewState]) {
        let calendar = Calendar.current
        let ratings: [Rating] = [.good, .good, .easy, .hard, .good, .again, .good]

        // Две первые карточки — «в работе»: интервалы и статусы как после учёбы.
        if let first = states.first {
            first.state = .review
            first.interval = 4 * 86_400
            first.dueDate = calendar.date(byAdding: .day, value: 2, to: .now) ?? .now
            first.lastReviewedAt = calendar.date(byAdding: .day, value: -2, to: .now)
        }
        if states.count > 1 {
            states[1].state = .learning
            states[1].interval = 600
            states[1].dueDate = .now
            states[1].lastReviewedAt = calendar.date(byAdding: .day, value: -1, to: .now)
        }

        for dayOffset in 0..<21 where dayOffset % 3 != 2 {  // «пропущенные» дни — дырки в теплокарте
            guard let day = calendar.date(byAdding: .day, value: -dayOffset, to: .now) else { continue }
            let reviewsThatDay = 2 + (dayOffset * 7) % 5
            for index in 0..<reviewsThatDay {
                let state = states[index % states.count]
                let log = ReviewLog(
                    cardID: state.card?.id ?? UUID(),
                    deckID: deck.id,
                    reviewStateID: state.id,
                    sessionID: nil,
                    rating: ratings[(dayOffset + index) % ratings.count],
                    direction: .forward,
                    stateBefore: index == 0 ? .notStudied : .learning,
                    timestamp: calendar.date(byAdding: .minute, value: index * 2, to: calendar.startOfDay(for: day).addingTimeInterval(9 * 3600)) ?? day,
                    intervalBefore: 0,
                    intervalAfter: Double(index + 1) * 86_400,
                    responseTimeMs: 3_500 + index * 700
                )
                context.insert(log)
            }
        }
    }
}
