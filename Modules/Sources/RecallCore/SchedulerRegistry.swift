import Foundation

/// Реестр доступных планировщиков. Заполняется при старте приложения
/// (`registerBuiltins` в RecallScheduling) и используется фичами/движком учёбы.
///
/// Потокобезопасен: регистрация обычно на старте, но lookup может прийти
/// из фоновой задачи (импорт, пересчёт расписания).
public final class SchedulerRegistry: @unchecked Sendable {
    public static let shared = SchedulerRegistry()

    private let lock = NSLock()
    private var storage: [SchedulerIdentifier: any Scheduler] = [:]
    private var order: [SchedulerIdentifier] = []

    public init() {}

    public func register(_ scheduler: any Scheduler) {
        lock.lock(); defer { lock.unlock() }
        if storage[scheduler.identifier] == nil {
            order.append(scheduler.identifier)
        }
        storage[scheduler.identifier] = scheduler
    }

    public func scheduler(for id: SchedulerIdentifier) -> (any Scheduler)? {
        lock.lock(); defer { lock.unlock() }
        return storage[id]
    }

    /// Возвращает планировщик по id, либо первый зарегистрированный как fallback.
    public func schedulerOrDefault(for id: SchedulerIdentifier) -> any Scheduler {
        lock.lock(); defer { lock.unlock() }
        if let found = storage[id] { return found }
        guard let firstID = order.first, let first = storage[firstID] else {
            preconditionFailure("SchedulerRegistry пуст — нужно вызвать registerBuiltins() при старте")
        }
        return first
    }

    /// Все планировщики в порядке регистрации (для списков выбора).
    public var all: [any Scheduler] {
        lock.lock(); defer { lock.unlock() }
        return order.compactMap { storage[$0] }
    }
}
