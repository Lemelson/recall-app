import Testing
import Foundation
import SwiftData
import RecallCore
import RecallPersistence

// Недельные лимиты ИИ на реальном SwiftData-стеке (in-memory): инкременты
// переживают сохранения, капы отсекают, смена недели сбрасывает счётчики.
@MainActor
@Suite("AI usage limits", .serialized)
struct AIUsageStoreTests {
    // Контейнер обязан жить до конца теста (см. StudyLoopTests).
    private func makeStack() throws -> (container: ModelContainer, context: ModelContext) {
        let container = try RecallModelContainer.make(inMemory: true)
        return (container, container.mainContext)
    }

    @Test("Генерации: инкременты видны через новый инстанс стора после save")
    func generationIncrementsSurviveSaves() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let store = AIUsageStore(context: context)

        try store.recordGeneration(tokens: 100)
        try store.recordGeneration(tokens: 50)

        // Новый инстанс над тем же контекстом читает сохранённое, не кэш.
        let reread = AIUsageStore(context: context)
        #expect(reread.current().generationRequests == 2)
        #expect(reread.current().tokensUsed == 150)
        #expect(reread.remainingGenerations() == AIUsageStore.weeklyGenerationLimit - 2)
        #expect(reread.canGenerate())

        // Строка расхода одна — current() не плодит дубликатов.
        #expect(try context.fetchCount(FetchDescriptor<AIUsage>()) == 1)
    }

    @Test("Генерации: недельный кап отсекает canGenerate ровно на лимите")
    func generationCapEnforced() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let store = AIUsageStore(context: context)

        store.current().generationRequests = AIUsageStore.weeklyGenerationLimit - 1
        try context.save()
        #expect(store.canGenerate())
        #expect(store.remainingGenerations() == 1)

        try store.recordGeneration(tokens: 10)
        #expect(!store.canGenerate())
        #expect(store.remainingGenerations() == 0)

        // Превышение не уводит remaining в минус.
        try store.recordGeneration(tokens: 10)
        #expect(store.remainingGenerations() == 0)
    }

    @Test("Транскрипция: инкременты и кап (зеркало генерации)")
    func transcriptionCapEnforced() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let store = AIUsageStore(context: context)

        try store.recordTranscription(seconds: 60)
        #expect(AIUsageStore(context: context).current().transcriptionSeconds == 60)
        #expect(store.remainingTranscriptionSeconds() == AIUsageStore.weeklyTranscriptionLimit - 60)

        try store.recordTranscription(seconds: AIUsageStore.weeklyTranscriptionLimit)
        #expect(!store.canTranscribe())
        #expect(store.remainingTranscriptionSeconds() == 0)
    }

    @Test("Смена недели прокручивает запись и сбрасывает счётчики")
    func weekRolloverResetsCounters() throws {
        let (container, context) = try makeStack()
        defer { withExtendedLifetime(container) {} }
        let store = AIUsageStore(context: context)

        let lastWeek = Date.now.addingTimeInterval(-7 * 86_400)
        try store.recordGeneration(tokens: 500, now: lastWeek)
        try store.recordTranscription(seconds: 900, now: lastWeek)
        #expect(store.current(now: lastWeek).generationRequests == 1)

        // Обращение на текущей неделе: счётчики обнулены, лимиты полные.
        let usage = store.current(now: .now)
        #expect(usage.generationRequests == 0)
        #expect(usage.tokensUsed == 0)
        #expect(usage.transcriptionSeconds == 0)
        #expect(store.remainingGenerations() == AIUsageStore.weeklyGenerationLimit)
        #expect(store.canGenerate())
        #expect(store.canTranscribe())
    }
}
