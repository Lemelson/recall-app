import Testing
import Foundation
@testable import RecallAI

@Suite("AI JSON parsing")
struct AIPromptsTests {
    @Test("Парсит чистый JSON в карточки")
    func parsesPlainJSON() throws {
        let json = #"{"cards":[{"front":"Hello","back":"Привет\n[priVET]"},{"front":"Bye","back":"Пока"}]}"#
        let cards = try AIPrompts.parseCards(from: json)
        #expect(cards.count == 2)
        #expect(cards[0].front == "Hello")
        #expect(cards[0].back.contains("priVET"))
    }

    @Test("Снимает markdown-фенсы ```json```")
    func stripsFences() throws {
        let fenced = "```json\n{\"cards\":[{\"front\":\"A\",\"back\":\"B\"}]}\n```"
        let cards = try AIPrompts.parseCards(from: fenced)
        #expect(cards.count == 1)
        #expect(cards[0].front == "A")
    }

    @Test("Пустые/битые карточки отбрасываются, пустой ответ — ошибка")
    func dropsEmpty() {
        let json = #"{"cards":[{"front":"  ","back":"x"},{"front":"y","back":"  "}]}"#
        #expect(throws: AIError.self) { _ = try AIPrompts.parseCards(from: json) }
    }

    @Test("Parses every field required by a Serbian travel template")
    func parsesCustomFields() throws {
        let fields = [
            GenerationField(key: "cueRU", displayName: "По-русски", isRequired: true),
            GenerationField(key: "cueEN", displayName: "English"),
            GenerationField(key: "serbianCyrillic", displayName: "Сербская кириллица", isRequired: true),
            GenerationField(key: "serbianLatin", displayName: "Latinica", isRequired: true),
        ]
        let json = #"{"cards":[{"fields":{"cueRU":"Спасибо","cueEN":"Thanks","serbianCyrillic":"Хвала","serbianLatin":"Hvala","ignored":"x"}}]}"#
        let cards = try AIPrompts.parseCards(from: json, fields: fields)
        #expect(cards.count == 1)
        #expect(cards[0].fields["serbianCyrillic"] == "Хвала")
        #expect(cards[0].fields["serbianLatin"] == "Hvala")
        #expect(cards[0].fields["ignored"] == nil)
    }
}

@Suite("Duplicate detector")
struct DuplicateDetectorTests {
    private func card(_ f: String, _ b: String) -> CardText {
        CardText(id: UUID(), front: f, back: b)
    }

    @Test("Идентичные карточки дают совпадение ~1.0")
    func identical() {
        let existing = [card("Како да стигнем до", "How do I get to")]
        let candidate = [card("Како да стигнем до", "How do I get to")]
        let matches = DuplicateDetector.findDuplicates(candidates: candidate, existing: existing)
        #expect(matches.count == 1)
        #expect(matches[0].score >= 0.99)
        #expect(!matches[0].overlappingWords.isEmpty)
    }

    @Test("Непересекающиеся карточки не помечаются")
    func disjoint() {
        let existing = [card("apple banana", "fruit basket")]
        let candidate = [card("quantum physics", "particle wave")]
        let matches = DuplicateDetector.findDuplicates(candidates: candidate, existing: existing)
        #expect(matches.isEmpty)
    }

    @Test("Ловит внутренние дубли внутри пачки кандидатов")
    func internalDuplicates() {
        let candidates = [
            card("good morning", "доброе утро"),
            card("good morning everyone", "доброе утро всем"),
        ]
        let matches = DuplicateDetector.findDuplicates(candidates: candidates, existing: [])
        #expect(matches.count == 1)   // вторая похожа на первую
    }

    @Test("Overlap coefficient: меньшая внутри большей = 1.0")
    func overlapCoefficient() {
        let (score, shared) = DuplicateDetector.similarity(["a", "b"], ["a", "b", "c", "d"])
        #expect(score == 1.0)
        #expect(shared.count == 2)
    }
}
