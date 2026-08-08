import Foundation
import Testing
@testable import RecallAI

@Suite("Duplicate detector regressions")
struct DuplicateDetectorRegressionTests {
    @Test("Exact one-character cards are still duplicates")
    func exactOneCharacterCards() {
        let existing = CardText(id: UUID(), front: "x", back: "y")
        let candidate = CardText(id: UUID(), front: "x", back: "y")

        let matches = DuplicateDetector.findDuplicates(
            candidates: [candidate],
            existing: [existing]
        )

        #expect(matches.count == 1)
        #expect(matches.first?.score == 1)
    }

    @Test("Shared question stopwords do not merge different learning intents")
    func contentWordsRemainDistinct() {
        let existing = CardText(
            id: UUID(),
            front: "Where is the bank?",
            back: "Где находится банк?"
        )
        let candidate = CardText(
            id: UUID(),
            front: "Where is the station?",
            back: "Где находится вокзал?"
        )

        let matches = DuplicateDetector.findDuplicates(
            candidates: [candidate],
            existing: [existing]
        )

        #expect(matches.isEmpty)
    }

    @Test("An alternate language or script can identify the duplicate")
    func alternateLanguageMatch() {
        let existing = CardText(
            id: UUID(),
            prompts: ["Как пройти к вокзалу?", "Where is the station?"],
            answers: ["Где је станица?", "Gde je stanica?"]
        )
        let candidate = CardText(
            id: UUID(),
            prompts: ["Где находится станция?", "Where is the station?"],
            answers: ["Куда иде овај воз?", "Kuda ide ovaj voz?"]
        )

        let matches = DuplicateDetector.findDuplicates(
            candidates: [candidate],
            existing: [existing]
        )

        #expect(matches.count == 1)
        #expect(matches.first?.score == 1)
    }
}
