import Testing
import Foundation
@testable import RecallSharing

@Suite("RecallDeck file codec")
struct RecallDeckFileTests {
    private var sample: SharedDeck {
        SharedDeck(
            name: "Serbian basics",
            summary: "Travel phrases",
            noteTypeID: "basic",
            schedulerType: "language",
            cards: [
                SharedCard(front: "Hello", back: "Zdravo\n[ZDRA-vo]"),
                SharedCard(fields: ["front": "Thanks", "back": "Hvala"], tags: ["phrases"]),
            ],
            exportedAt: Date(timeIntervalSince1970: 1_000_000)
        )
    }

    @Test("Round-trip: encode → decode сохраняет колоду без потерь")
    func roundTrip() throws {
        let data = try RecallDeckFile.encode(sample)
        let decoded = try RecallDeckFile.decode(data)
        #expect(decoded == sample)
    }

    @Test("Файл из будущей версии формата отклоняется с внятной ошибкой")
    func futureVersionRejected() throws {
        var future = sample
        future.formatVersion = 99
        let data = try RecallDeckFile.encode(future)
        #expect(throws: RecallDeckFile.FileError.self) { try RecallDeckFile.decode(data) }
    }

    @Test("Мусор на входе — ошибка corrupted, а не крэш")
    func corruptedInput() {
        #expect(throws: RecallDeckFile.FileError.self) {
            try RecallDeckFile.decode(Data("not a deck".utf8))
        }
    }

    @Test("Имя файла безопасно для файловой системы")
    func safeFileName() {
        var deck = sample
        deck.name = "A/B: C? *D*"
        #expect(RecallDeckFile.fileName(for: deck) == "AB C D.recalldeck")
        deck.name = "   "
        #expect(RecallDeckFile.fileName(for: deck) == "Deck.recalldeck")
    }
}

@Suite("Share codes")
struct ShareCodeTests {
    @Test("Генерация: 8 символов из безопасного алфавита")
    func generation() {
        for _ in 0..<50 {
            let code = ShareCode.generate()
            #expect(code.rawValue.count == ShareCode.length)
            #expect(code.rawValue.allSatisfy { ShareCode.alphabet.contains($0) })
            #expect(code.isPlausible)
        }
    }

    @Test("Ввод пользователя нормализуется: регистр, пробелы, дефисы")
    func userInputNormalisation() {
        let code = ShareCode(userInput: " ab2-3cd4 ef ")
        #expect(code.rawValue == "AB23CD4EF".filter { ShareCode.alphabet.contains($0) })
        #expect(ShareCode(userInput: "ab23cd4e").rawValue == "AB23CD4E")
        #expect(ShareCode(userInput: "ab23cd4e").isPlausible)
        #expect(!ShareCode(userInput: "abc").isPlausible)
    }

    @Test("Бэкенд без конфигурации честно сообщает notConfigured")
    func unconfiguredBackend() async {
        let config = SharingConfiguration()
        let backend = SupabaseSharingBackend(configuration: config)
        #expect(!backend.isConfigured)
        await #expect(throws: SharingError.notConfigured) {
            _ = try await backend.fetch(ShareCode(rawValue: "AB23CD4E"))
        }
    }
}
