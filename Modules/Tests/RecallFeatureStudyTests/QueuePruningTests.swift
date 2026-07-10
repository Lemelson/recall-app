import Testing
@testable import RecallFeatureStudy

// Чистая логика перестройки очереди (freeze mid-session) — без SwiftData.
@Suite("Queue pruning")
struct QueuePruningTests {
    private final class Item {
        var suspended: Bool
        init(_ suspended: Bool) { self.suspended = suspended }
    }

    @Test("Suspended до индекса сдвигают индекс, текущий остаётся текущим")
    func removedBeforeShiftsIndex() {
        let items = [Item(true), Item(false), Item(false)]
        let result = StudySessionModel.prunedQueue(items, index: 1) { $0.suspended }
        #expect(result.queue.count == 2)
        #expect(result.index == 0)
        #expect(result.queue[result.index] === items[1])
    }

    @Test("Suspended текущий удаляется, индекс указывает на следующего")
    func removedCurrentPointsToNext() {
        let items = [Item(false), Item(true), Item(false)]
        let result = StudySessionModel.prunedQueue(items, index: 1) { $0.suspended }
        #expect(result.queue.count == 2)
        #expect(result.index == 1)
        #expect(result.queue[result.index] === items[2])
    }

    @Test("Suspended после индекса не влияют на позицию")
    func removedAfterKeepsIndex() {
        let items = [Item(false), Item(false), Item(true)]
        let result = StudySessionModel.prunedQueue(items, index: 1) { $0.suspended }
        #expect(result.queue.count == 2)
        #expect(result.index == 1)
        #expect(result.queue[result.index] === items[1])
    }

    @Test("Suspended текущий в хвосте — индекс упирается в конец очереди")
    func removedTailClampsToCount() {
        let items = [Item(false), Item(false), Item(true)]
        let result = StudySessionModel.prunedQueue(items, index: 2) { $0.suspended }
        #expect(result.queue.count == 2)
        #expect(result.index == 2)   // == queue.count → очередь исчерпана
    }

    @Test("Все suspended — пустая очередь, индекс 0")
    func allSuspendedEmptiesQueue() {
        let items = [Item(true), Item(true)]
        let result = StudySessionModel.prunedQueue(items, index: 1) { $0.suspended }
        #expect(result.queue.isEmpty)
        #expect(result.index == 0)
    }

    @Test("Без suspended очередь и индекс не меняются")
    func noSuspendedNoChange() {
        let items = [Item(false), Item(false)]
        let result = StudySessionModel.prunedQueue(items, index: 1) { $0.suspended }
        #expect(result.queue.count == 2)
        #expect(result.index == 1)
    }
}
