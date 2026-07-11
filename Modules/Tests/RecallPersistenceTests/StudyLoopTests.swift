import Testing
import Foundation
import SwiftData
import RecallPersistence
import RecallScheduling
import RecallCore

// Интеграционные тесты основного цикла на реальном SwiftData-стеке.
//
// Раньше сьют был .disabled: на прежних тулчейнах инициализация ModelContainer
// на macOS-хосте под SPM-харнессом падала (SIGTRAP). На текущем тулчейне
// контейнер стабилен (проверено многократными прогонами), поэтому сьют включён.
// Если хост снова начнёт падать — возвращать .disabled, тесты не удалять:
// это исполняемая спецификация цикла.
@MainActor
@Suite("Study loop integration", .serialized)
struct StudyLoopTests {
    // Контейнер обязан жить до конца теста: mainContext его не удерживает,
    // и ранний dealloc контейнера сбрасывает контекст, убивая все инстансы моделей.
    private func makeStack() throws -> (container: ModelContainer, context: ModelContext) {
        NoteTypeRegistry.shared.registerBuiltins()
        Schedulers.registerBuiltins()
        let container = try RecallModelContainer.make(inMemory: true)
        return (container, container.mainContext)
    }

    @Test("Создание колоды, добавление карточек, статистика и очередь")
    func createDeckAddCardsBuildQueue() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Test", schedulerType: .sm2, noteTypeID: .basic)

        let cardRepo = CardRepository(context: context)
        for i in 0..<3 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
        }

        let service = SchedulingService(context: context)
        let stats = service.statistics(for: deck)
        #expect(stats.totalCards == 3)
        #expect(stats.notStudied == 3)
        #expect(stats.todayNew == 3)
        #expect(stats.todayTotal == 3)

        let queue = service.todayQueue(for: deck)
        #expect(queue.count == 3)
        #expect(queue.allSatisfy { $0.state == .notStudied })
    }

    @Test("Оценка карточки двигает состояние и пишет лог")
    func gradingTransitionsAndLogs() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Test", noteTypeID: .basic)
        let cardRepo = CardRepository(context: context)
        for i in 0..<2 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
        }

        let service = SchedulingService(context: context)
        let queue = service.todayQueue(for: deck)
        let session = try service.startSession(for: deck)

        _ = try service.grade(queue[0], rating: .good, in: deck, session: session)
        #expect(queue[0].state == .learning)

        _ = try service.grade(queue[1], rating: .easy, in: deck, session: session)
        #expect(queue[1].state == .review)
        #expect(queue[1].interval == 4 * 86_400)

        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        #expect(logs.count == 2)
        #expect(logs.allSatisfy { $0.stateBefore == .notStudied })
        #expect(session.cardsReviewed == 2)
        #expect(service.statistics(for: deck).notStudied == 0)
    }

    @Test("Reverse-карточка создаёт два состояния повторения")
    func reverseCreatesTwoStates() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Rev", noteTypeID: .basic)
        let card = try CardRepository(context: context)
            .addCard(to: deck, fieldValues: ["front": .text("f"), "back": .text("b")], reverse: true)
        #expect(card.reviewStates.count == 2)
        #expect(Set(card.reviewStates.map(\.direction)) == [.forward, .reverse])
    }

    @Test("Заморозка исключает карточку из очереди на сегодня")
    func freezeExcludesFromQueue() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Freeze", noteTypeID: .basic)
        let cardRepo = CardRepository(context: context)
        let card = try cardRepo.addCard(to: deck, fieldValues: ["front": .text("f"), "back": .text("b")], reverse: false)
        try cardRepo.setFrozen(card, true)
        #expect(SchedulingService(context: context).todayQueue(for: deck).isEmpty)
        #expect(SchedulingService(context: context).statistics(for: deck).todayTotal == 0)
    }

    @Test("Reverse-колода: статистика совпадает с очередью (по состояниям, не карточкам)")
    func statsMatchQueueForReverseDeck() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Rev", noteTypeID: .basic)
        let cardRepo = CardRepository(context: context)
        for i in 0..<3 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: true)
        }

        let service = SchedulingService(context: context)
        let stats = service.statistics(for: deck)
        let queue = service.todayQueue(for: deck)

        // 3 карточки × 2 направления = 6 новых состояний.
        #expect(stats.todayNew == 6)
        #expect(queue.count == 6)
        #expect(stats.todayTotal == queue.count)
        // Состав колоды при этом остаётся покарточным.
        #expect(stats.totalCards == 3)
        #expect(stats.notStudied == 3)
    }

    @Test("Выпущенный forward не прячет новый reverse из «на сегодня»")
    func graduatedForwardKeepsReverseVisible() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Rev", noteTypeID: .basic)
        let card = try CardRepository(context: context)
            .addCard(to: deck, fieldValues: ["front": .text("f"), "back": .text("b")], reverse: true)

        let service = SchedulingService(context: context)
        let forward = try #require(card.reviewStates.first { $0.direction == .forward })
        _ = try service.grade(forward, rating: .easy, in: deck, session: nil)
        #expect(forward.state == .review)   // выпущен, due в будущем

        let stats = service.statistics(for: deck)
        let queue = service.todayQueue(for: deck)
        // Reverse-направление остаётся новым и изучаемым — раньше здесь было «0 cards for today».
        #expect(queue.count == 1)
        #expect(queue.first?.direction == .reverse)
        #expect(stats.todayNew == 1)
        #expect(stats.todayTotal == queue.count)
    }

    @Test("reviewsPerDayLimit ограничивает и очередь, и статистику")
    func reviewsPerDayLimitCaps() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Limit", noteTypeID: .basic)
        deck.reviewsPerDayLimit = 2
        let cardRepo = CardRepository(context: context)
        for i in 0..<4 {
            let card = try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
            let rs = try #require(card.reviewStates.first)
            rs.state = .review
            rs.dueDate = Date.now.addingTimeInterval(-3_600)
        }
        try context.save()

        let service = SchedulingService(context: context)
        #expect(service.statistics(for: deck).todayReview == 2)
        let queue = service.todayQueue(for: deck)
        #expect(queue.count == 2)

        // Два ответа по не-новым состояниям вычерпывают лимит: очередь и стата — по нулям,
        // хотя due-повторов ещё два.
        for rs in queue { _ = try service.grade(rs, rating: .good, in: deck, session: nil) }
        #expect(service.statistics(for: deck).todayReview == 0)
        #expect(service.todayQueue(for: deck).isEmpty)
    }

    @Test("Learning-шаги не расходуют лимит повторов")
    func learningStepsDoNotConsumeReviewLimit() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Mix", schedulerType: .sm2, noteTypeID: .basic)
        deck.reviewsPerDayLimit = 2
        let cardRepo = CardRepository(context: context)
        // Два due-повтора…
        for i in 0..<2 {
            let card = try cardRepo.addCard(to: deck, fieldValues: ["front": .text("R\(i)"), "back": .text("A\(i)")], reverse: false)
            let rs = try #require(card.reviewStates.first)
            rs.state = .review
            rs.dueDate = Date.now.addingTimeInterval(-3_600)
        }
        // …и две новые карточки.
        var fresh: [ReviewState] = []
        for i in 0..<2 {
            let card = try cardRepo.addCard(to: deck, fieldValues: ["front": .text("N\(i)"), "back": .text("A\(i)")], reverse: false)
            fresh.append(try #require(card.reviewStates.first))
        }
        try context.save()

        let service = SchedulingService(context: context)
        // Каждая новая проходит learning-шаги: интро (stateBefore == notStudied)
        // + шаг (stateBefore == learning). Ни один из 4 ответов — не due-повтор,
        // поэтому бюджет reviewsPerDayLimit они трогать не должны. Раньше 2 шаговых
        // ответа обнуляли лимит 2, и due-повторы молча исчезали из очереди.
        for rs in fresh {
            _ = try service.grade(rs, rating: .good, in: deck, session: nil)   // notStudied → learning
            _ = try service.grade(rs, rating: .good, in: deck, session: nil)   // learning-шаг → выпуск
        }

        #expect(service.statistics(for: deck).todayReview == 2)
        let queue = service.todayQueue(for: deck)
        #expect(queue.filter { $0.state == .review }.count == 2)

        // Ответ по due-повтору — единственное, что расходует лимит.
        let due = try #require(queue.first { $0.state == .review })
        _ = try service.grade(due, rating: .good, in: deck, session: nil)
        #expect(service.statistics(for: deck).todayReview == 1)
    }

    @Test("Удаление колоды не оставляет осиротевших состояний и логов")
    func deckDeleteLeavesNoOrphans() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Doomed", noteTypeID: .basic)
        let cardRepo = CardRepository(context: context)
        for i in 0..<3 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: true)
        }
        let service = SchedulingService(context: context)
        for rs in service.todayQueue(for: deck).prefix(4) {
            _ = try service.grade(rs, rating: .good, in: deck, session: nil)
        }
        #expect(try context.fetchCount(FetchDescriptor<ReviewLog>()) == 4)
        #expect(try context.fetchCount(FetchDescriptor<ReviewState>()) == 6)

        try DeckRepository(context: context).delete(deck)

        // Каскад (Card, ReviewState) + ручная чистка ReviewLog: сирот нет.
        #expect(try context.fetchCount(FetchDescriptor<Card>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<ReviewState>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<ReviewLog>()) == 0)
    }

    @Test("Удаление карточки чистит её состояния и логи, чужие не трогает")
    func cardDeleteCleansOwnTrailOnly() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Mixed", noteTypeID: .basic)
        let cardRepo = CardRepository(context: context)
        let doomed = try cardRepo.addCard(to: deck, fieldValues: ["front": .text("bye"), "back": .text("b")], reverse: false)
        let kept = try cardRepo.addCard(to: deck, fieldValues: ["front": .text("hi"), "back": .text("b")], reverse: false)

        let service = SchedulingService(context: context)
        for rs in service.todayQueue(for: deck) {
            _ = try service.grade(rs, rating: .good, in: deck, session: nil)
        }
        #expect(try context.fetchCount(FetchDescriptor<ReviewLog>()) == 2)

        try cardRepo.delete(doomed)

        #expect(try context.fetchCount(FetchDescriptor<Card>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<ReviewState>()) == 1)
        let keptID = kept.id
        let logs = try context.fetch(FetchDescriptor<ReviewLog>())
        #expect(logs.count == 1)
        #expect(logs.allSatisfy { $0.cardID == keptID })
    }

    @Test("Fast review: повторные ответы не съедают дневной лимит новых")
    func fastReviewAnswersDoNotEatNewAllowance() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Cram", schedulerType: .fastReview, noteTypeID: .basic)
        deck.newCardsPerDayLimit = 4
        let cardRepo = CardRepository(context: context)
        for i in 0..<3 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
        }
        try context.save()

        let service = SchedulingService(context: context)
        let queue = service.todayQueue(for: deck)
        #expect(queue.allSatisfy { $0.state == .notStudied })   // cram-карточки стартуют новыми

        // Вводим две новые, затем прогоняем их ещё по два раза (6 ответов, все с interval == 0).
        for rs in queue.prefix(2) {
            _ = try service.grade(rs, rating: .good, in: deck, session: nil)
            _ = try service.grade(rs, rating: .good, in: deck, session: nil)
            _ = try service.grade(rs, rating: .good, in: deck, session: nil)
        }

        // Интро — только ответы со stateBefore == notStudied: 2, а не 6.
        // Старая эвристика intervalBefore == 0 насчитала бы 6 и обнулила остаток лимита.
        // (Cram новые не дозирует — metersNewCards == false, — поэтому «новых на сегодня»
        // ровно столько, сколько осталось неизученных: 1.)
        let stats = service.statistics(for: deck)
        #expect(stats.todayNew == 1)   // единственная оставшаяся notStudied
        let rebuilt = service.todayQueue(for: deck)
        #expect(rebuilt.filter { $0.state == .notStudied }.count == 1)
        #expect(stats.todayTotal == rebuilt.count)
    }

    @Test("Fast review: дневной лимит новых не дозирует cram-колоду")
    func fastReviewIgnoresNewCardLimit() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let deck = try DeckRepository(context: context).createDeck(name: "Cram", schedulerType: .fastReview, noteTypeID: .basic)
        // Для расписаний лимит 0 значит «новые не вводим» — cram обязан его игнорировать,
        // иначе колода «карточки всегда доступны по запросу» была бы неизучаемой вовсе.
        deck.newCardsPerDayLimit = 0
        let cardRepo = CardRepository(context: context)
        for i in 0..<30 {
            try cardRepo.addCard(to: deck, fieldValues: ["front": .text("Q\(i)"), "back": .text("A\(i)")], reverse: false)
        }
        try context.save()

        let service = SchedulingService(context: context)
        #expect(service.statistics(for: deck).todayNew == 30)
        #expect(service.todayQueue(for: deck).count == 30)

        // Малый лимит тоже не режет пачку.
        deck.newCardsPerDayLimit = 5
        try context.save()
        #expect(service.todayQueue(for: deck).count == 30)
        #expect(service.statistics(for: deck).todayNew == 30)
    }
}
