import Foundation
import SwiftData
import os

/// Учёт расхода ИИ и проверка недельных лимитов. Лимиты — заготовка под платную
/// подписку: сейчас отображаются и жёстко ограничивают транскрипцию и генерацию.
@MainActor
public struct AIUsageStore {
    /// Лимит длительности транскрипции в неделю (30 минут).
    public static let weeklyTranscriptionLimit: Double = 30 * 60
    /// Лимит одной записи (5 минут).
    public static let singleRecordingLimit: Double = 5 * 60
    /// Лимит запусков генерации карточек в неделю (запросы, не токены).
    public static let weeklyGenerationLimit: Int = 100

    /// Read-пути не бросают (лимиты должны считаться всегда) — ошибки сюда.
    private static let log = Logger(subsystem: "com.recall.app", category: "ai-usage")

    private let context: ModelContext

    public init(context: ModelContext) { self.context = context }

    /// Текущая запись расхода; создаётся и прокручивается при смене недели.
    @discardableResult
    public func current(now: Date = .now) -> AIUsage {
        let weekStart = Self.weekStart(for: now)
        var fetched: AIUsage?
        do {
            fetched = try context.fetch(FetchDescriptor<AIUsage>()).first
        } catch {
            Self.log.error("AIUsage fetch failed: \(String(describing: error))")
        }
        let usage = fetched ?? {
            let fresh = AIUsage()
            // Выравниваем по началу недели `now`: сырой Date.now приписал бы
            // расход не той неделе и сломал бы прокрутку.
            fresh.weekStart = weekStart
            context.insert(fresh)
            // Сразу фиксируем строку: иначе повторный current() до первого save()
            // мог бы вставить дубликат, и лимиты считались бы по неверной записи.
            saveLoggingFailure("AIUsage insert")
            return fresh
        }()
        if usage.weekStart < weekStart {
            usage.weekStart = weekStart
            usage.transcriptionSeconds = 0
            usage.generationRequests = 0
            usage.tokensUsed = 0
            // Фиксируем прокрутку недели сразу: иначе сброс жил бы только в памяти
            // и мог потеряться, если следующий вызов не дойдёт до save().
            saveLoggingFailure("AIUsage week rollover")
        }
        return usage
    }

    // MARK: Транскрипция

    public func remainingTranscriptionSeconds(now: Date = .now) -> Double {
        max(0, Self.weeklyTranscriptionLimit - current(now: now).transcriptionSeconds)
    }

    public func canTranscribe(now: Date = .now) -> Bool {
        remainingTranscriptionSeconds(now: now) > 0
    }

    public func recordTranscription(seconds: Double, now: Date = .now) throws {
        let usage = current(now: now)
        usage.transcriptionSeconds += max(0, seconds)
        try context.save()
    }

    // MARK: Генерация

    public func remainingGenerations(now: Date = .now) -> Int {
        max(0, Self.weeklyGenerationLimit - current(now: now).generationRequests)
    }

    public func canGenerate(now: Date = .now) -> Bool {
        remainingGenerations(now: now) > 0
    }

    public func recordGeneration(tokens: Int, now: Date = .now) throws {
        let usage = current(now: now)
        usage.generationRequests += 1
        usage.tokensUsed += max(0, tokens)
        try context.save()
    }

    // MARK: Служебное

    /// save() внутри read-пути: молча глотать нельзя, бросать некуда — логируем.
    private func saveLoggingFailure(_ what: StaticString) {
        do { try context.save() }
        catch { Self.log.error("\(what) save failed: \(String(describing: error))") }
    }

    static func weekStart(for date: Date) -> Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: date)?.start
            ?? Calendar.current.startOfDay(for: date)
    }
}
