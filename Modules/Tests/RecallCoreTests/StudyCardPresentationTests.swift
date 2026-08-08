import Testing
@testable import RecallCore

@Suite("Direction-aware language-card presentation")
struct StudyCardPresentationTests {
    private let values: CardFieldValues = [
        "cueRU": .text("Спасибо большое"),
        "cueEN": .text("Thank you very much"),
        "serbianCyrillic": .text("Хвала пуно!"),
        "serbianLatin": .text("Hvala puno!"),
        "pronunciation": .text("хвала пуно"),
        "usage": .text("Нейтрально и естественно"),
    ]

    @Test("Forward asks in RU/EN and answers in Serbian")
    func forwardPresentation() {
        let presentation = StudyCardPresentation(
            blueprint: .serbianTravel,
            values: values,
            direction: .forward
        )
        #expect(presentation.promptFace.fieldKeys == ["cueRU", "cueEN"])
        #expect(presentation.answerFace.fieldKeys == ["serbianCyrillic", "serbianLatin", "pronunciation", "usage"])
        #expect(Set(presentation.acceptedAnswers) == Set(["Хвала пуно!", "Hvala puno!"]))
        #expect(presentation.promptSpeech == nil)
        #expect(presentation.answerSpeech == .init(text: "Hvala puno!", languageCode: "sr-RS"))
    }

    @Test("Reverse asks only in real Serbian scripts and answers in RU or EN")
    func reversePresentation() {
        let presentation = StudyCardPresentation(
            blueprint: .serbianTravel,
            values: values,
            direction: .reverse
        )
        #expect(presentation.promptFace.fieldKeys == ["serbianCyrillic", "serbianLatin"])
        #expect(presentation.answerFace.fieldKeys == ["cueRU", "cueEN"])
        #expect(Set(presentation.acceptedAnswers) == Set(["Спасибо большое", "Thank you very much"]))
        #expect(presentation.promptSpeech == .init(text: "Hvala puno!", languageCode: "sr-RS"))
        #expect(presentation.answerSpeech == nil)
    }

    @Test("Typed answer accepts either script but preserves Serbian diacritics")
    func typedAnswers() {
        let accepted = ["Ћао", "Ćao"]
        #expect(TypedAnswerEvaluator.isCorrect("  ЋАО! ", acceptedAnswers: accepted))
        #expect(TypedAnswerEvaluator.isCorrect("ćao.", acceptedAnswers: accepted))
        #expect(!TypedAnswerEvaluator.isCorrect("cao", acceptedAnswers: accepted))
    }
}
