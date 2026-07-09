import Foundation
import SwiftData

/// Учёт расхода ИИ и проверка недельных лимитов. Лимиты — заготовка под платную
/// подписку: сейчас просто отображаются и мягко ограничивают транскрипцию.
@MainActor
public struct AIUsageStore {
    /// Лимит длительности транскрипции в неделю (30 минут).
    public static let weeklyTranscriptionLimit: Double = 30 * 60
    /// Лимит одной записи (5 минут).
    public static let singleRecordingLimit: Double = 5 * 60

    private let context: ModelContext

    public init(context: ModelContext) { self.context = context }

    /// Текущая запись расхода; создаётся и прокручивается при смене недели.
    @discardableResult
    public func current(now: Date = .now) -> AIUsage {
        let weekStart = Self.weekStart(for: now)
        let usage = (try? context.fetch(FetchDescriptor<AIUsage>()))?.first ?? {
            let fresh = AIUsage()
            context.insert(fresh)
            // Сразу фиксируем строку: иначе повторный current() до первого save()
            // мог бы вставить дубликат, и лимиты считались бы по неверной записи.
            try? context.save()
            return fresh
        }()
        if usage.weekStart < weekStart {
            usage.weekStart = weekStart
            usage.transcriptionSeconds = 0
            usage.generationRequests = 0
            usage.tokensUsed = 0
            // Фиксируем прокрутку недели сразу: иначе сброс жил бы только в памяти
            // и мог потеряться, если следующий вызов не дойдёт до save().
            try? context.save()
        }
        return usage
    }

    public func remainingTranscriptionSeconds(now: Date = .now) -> Double {
        max(0, Self.weeklyTranscriptionLimit - current(now: now).transcriptionSeconds)
    }

    public func canTranscribe(now: Date = .now) -> Bool {
        remainingTranscriptionSeconds(now: now) > 0
    }

    public func recordTranscription(seconds: Double, now: Date = .now) {
        let usage = current(now: now)
        usage.transcriptionSeconds += max(0, seconds)
        try? context.save()
    }

    public func recordGeneration(tokens: Int, now: Date = .now) {
        let usage = current(now: now)
        usage.generationRequests += 1
        usage.tokensUsed += max(0, tokens)
        try? context.save()
    }

    static func weekStart(for date: Date) -> Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: date)?.start
            ?? Calendar.current.startOfDay(for: date)
    }
}
