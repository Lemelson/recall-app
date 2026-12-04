import SwiftUI
import SwiftData
import RecallCore
import RecallPersistence
import RecallServices
import os

/// Движок учебной сессии (UI-сторона). Держит очередь, текущую карточку, undo и итоги.
/// Деталей алгоритма не знает — всё через `SchedulingService` + `Scheduler` колоды.
@MainActor
@Observable
public final class StudySessionModel {
    private static let log = Logger(subsystem: "com.recall.app", category: "study-session")
    private let deck: Deck
    private let context: ModelContext
    private let service: SchedulingService
    let haptics: HapticsService

    public private(set) var queue: [ReviewState] = []
    public private(set) var index = 0
    public var isRevealed = false
    public private(set) var finished = false
    public var errorMessage: String?

    public private(set) var reviewedCount = 0
    public private(set) var learnedCount = 0
    private var session: StudySession?
    private let startedAt = Date.now
    /// Момент раскрытия текущей карточки — для замера времени ответа (reveal → grade).
    private var revealedAt: Date?

    private struct UndoEntry {
        let reviewState: ReviewState
        let before: ReviewStateSnapshot
        let log: ReviewLog
        let graduated: Bool
        let requeued: Bool
        /// Была ли карточка раскрыта в момент оценки — чтобы undo вернул именно то состояние.
        let wasRevealed: Bool
    }
    private var undoStack: [UndoEntry] = []

    /// Горизонт «показать ещё раз в этой сессии» (как learn-ahead в Anki): карточка,
    /// ушедшая на короткий learning-шаг, возвращается в конец очереди, а не ждёт
    /// следующей сессии. interval > 0 отсекает режимы без расписания (Fast review).
    private static let requeueHorizon: TimeInterval = 20 * 60

    public init(deck: Deck, context: ModelContext, haptics: HapticsService) {
        self.deck = deck
        self.context = context
        self.haptics = haptics
        self.service = SchedulingService(context: context)
        self.queue = service.todayQueue(for: deck)
        // Пустую сессию не создаём — иначе «нечего учить» плодит висячие строки без ответов.
        if queue.isEmpty {
            self.session = nil
        } else {
            do {
                self.session = try service.startSession(for: deck)
            } catch {
                self.session = nil
                self.errorMessage = "Recall couldn’t start the session record. Your answers can still be saved, but this session may be missing from summary history. \(error.localizedDescription)"
            }
        }
    }

    public var current: ReviewState? { index < queue.count ? queue[index] : nil }
    public var total: Int { queue.count }
    /// One-based position for the visible card. Zero means there is no current card.
    public var currentPosition: Int { current == nil ? 0 : index + 1 }
    /// Completed-work progress stays zero-based even though the visible position is one-based.
    public var progressFraction: Double { total > 0 ? Double(index) / Double(total) : 0 }
    public var canUndo: Bool { !undoStack.isEmpty }
    public var deckName: String { deck.name }
    public var elapsed: TimeInterval { Date.now.timeIntervalSince(startedAt) }

    var blueprint: NoteTypeBlueprint {
        NoteTypeRegistry.shared.blueprintOrBasic(for: current?.card?.noteTypeID ?? deck.noteTypeID)
    }

    public var intervals: [Rating: TimeInterval] {
        guard let current else { return [:] }
        return service.previewIntervals(for: current, in: deck)
    }

    public func reveal() {
        guard !isRevealed else { return }
        isRevealed = true
        revealedAt = .now
        haptics.impact(.light)
    }

    @discardableResult
    public func grade(_ rating: Rating) -> Bool {
        guard let rs = current else { return false }
        let before = rs.snapshot
        let wasLearning = before.state == .notStudied || before.state == .learning

        // Время ответа: от раскрытия оборота до оценки (кап 5 мин, чтобы «отвлёкся» не искажал).
        let responseMs: Int = revealedAt.map { min(300_000, max(0, Int(Date.now.timeIntervalSince($0) * 1000))) } ?? 0
        let log: ReviewLog
        do {
            log = try service.grade(
                rs,
                rating: rating,
                in: deck,
                session: session,
                responseTimeMs: responseMs
            )
        } catch {
            errorMessage = "Your answer wasn't saved. Please try again. \(error.localizedDescription)"
            haptics.notify(.error)
            return false
        }

        errorMessage = nil
        haptics.impact(rating.impact)
        let after = rs.snapshot
        let graduated = wasLearning && (after.state == .review || after.state == .mastered)

        // Learning-шаг в пределах горизонта — карточка вернётся ещё раз в этой сессии.
        let requeued = after.state == .learning
            && after.interval > 0
            && after.interval <= Self.requeueHorizon
        if requeued { queue.append(rs) }

        undoStack.append(UndoEntry(reviewState: rs, before: before, log: log, graduated: graduated, requeued: requeued, wasRevealed: isRevealed))

        reviewedCount += 1
        if graduated { learnedCount += 1 }

        index += 1
        isRevealed = false
        revealedAt = nil
        if index >= queue.count { finish() }
        return true
    }

    /// Пользователь вышел из сессии, не доведя очередь до конца. Если он не ответил
    /// ни на одну карточку — удаляем пустую сессию, иначе аккуратно её закрываем.
    /// Без этого exit-по-крестику оставлял `endedAt == nil` навсегда.
    public func abandon() {
        guard !finished, let session else { return }
        if reviewedCount == 0 {
            context.delete(session)
            do {
                try context.save()
            } catch {
                context.rollback()
                Self.log.error("Empty study-session cleanup failed: \(String(describing: error), privacy: .public)")
            }
        } else {
            do {
                try service.endSession(session)
            } catch {
                Self.log.error("Abandoned study-session close failed: \(String(describing: error), privacy: .public)")
            }
        }
        self.session = nil
    }

    /// Убирает suspended-состояния из живой очереди (freeze из шита действий)
    /// и пропускает текущую карточку (reset без заморозки): действия должны
    /// сработать немедленно, а не после перезапуска сессии.
    public func skipCurrentAndDropSuspended() {
        guard index < queue.count else { return }
        let current = queue[index]
        let pruned = Self.prunedQueue(queue, index: index) { $0.isSuspended }
        var newIndex = pruned.index
        // Уцелевшая текущая — значит её не заморозили, а сбросили: пропускаем вручную.
        if newIndex < pruned.queue.count, pruned.queue[newIndex] === current { newIndex += 1 }
        queue = pruned.queue
        index = min(newIndex, queue.count)
        isRevealed = false
        revealedAt = nil
        if index >= queue.count { finish() }
    }

    /// Чистая перестройка очереди без suspended-элементов с поправкой индекса.
    /// Generic по элементу, чтобы гоняться на хосте без SwiftData-контейнера.
    nonisolated static func prunedQueue<Element>(
        _ queue: [Element],
        index: Int,
        isSuspended: (Element) -> Bool
    ) -> (queue: [Element], index: Int) {
        var kept: [Element] = []
        kept.reserveCapacity(queue.count)
        var newIndex = index
        for (position, element) in queue.enumerated() {
            if isSuspended(element) {
                if position < index { newIndex -= 1 }
            } else {
                kept.append(element)
            }
        }
        return (kept, max(0, min(newIndex, kept.count)))
    }

    public func undo() {
        guard let entry = undoStack.popLast() else { return }
        entry.reviewState.apply(entry.before)
        context.delete(entry.log)
        if let session {
            session.cardsReviewed = max(0, session.cardsReviewed - 1)
            if entry.graduated { session.cardsLearned = max(0, session.cardsLearned - 1) }
            session.endedAt = nil
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            undoStack.append(entry)
            errorMessage = "The last answer could not be undone. \(error.localizedDescription)"
            haptics.notify(.error)
            return
        }

        // Оценки добавляют в конец очереди максимум один элемент, undo идёт строго
        // в обратном порядке — снимаем последний перепоказ этой карточки из ещё
        // не показанной части. Поиск по identity: skipCurrentAndDropSuspended мог
        // уже удалить перепоказ, слепой removeLast() снял бы чужой элемент.
        if entry.requeued,
           let tail = queue.lastIndex(where: { $0 === entry.reviewState }), tail >= index {
            queue.remove(at: tail)
        }
        reviewedCount = max(0, reviewedCount - 1)
        if entry.graduated { learnedCount = max(0, learnedCount - 1) }

        // Индекс не декрементируем вслепую: reset-пропуск (skipCurrentAndDropSuspended)
        // двигает index без undo-записи, и «index − 1» показал бы чужую карточку,
        // а отменённая больше не появилась бы. Возвращаемся к фактической позиции
        // отменённого показа — последнее вхождение по identity (более ранние вхождения
        // принадлежат прежним перепоказам этой же learning-карточки).
        if let position = queue.lastIndex(where: { $0 === entry.reviewState }) {
            index = position
        } else {
            // Prune выкинул элемент целиком — возвращаем его на текущую позицию,
            // иначе undo «терял» бы карточку.
            index = min(index, queue.count)
            queue.insert(entry.reviewState, at: index)
        }
        finished = false
        isRevealed = entry.wasRevealed
        errorMessage = nil
        haptics.selection()
    }

    public func finish() {
        isRevealed = false
        if let session {
            do {
                try service.endSession(session)
            } catch {
                errorMessage = "Your answers were saved, but Recall couldn’t close the session summary. \(error.localizedDescription)"
                haptics.notify(.error)
            }
        }
        finished = true
        if errorMessage == nil {
            haptics.notify(.success)
        }
    }
}

private extension Rating {
    var impact: HapticsService.Impact {
        switch self {
        case .again: return .heavy
        case .hard:  return .medium
        case .good:  return .light
        case .easy:  return .soft
        }
    }
}
