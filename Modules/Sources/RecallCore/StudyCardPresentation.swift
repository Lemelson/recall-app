import Foundation

/// Direction-aware, UI-independent projection of one card review.
/// Keeping this in RecallCore makes reverse rendering, typed answers and speech
/// deterministic and directly testable without a simulator.
public struct StudyCardPresentation: Sendable, Equatable {
    public struct Speech: Sendable, Equatable {
        public let text: String
        public let languageCode: String
    }

    public let promptFace: CardFace
    public let answerFace: CardFace
    public let acceptedAnswers: [String]
    public let promptSpeech: Speech?
    public let answerSpeech: Speech?

    public init(
        blueprint: NoteTypeBlueprint,
        values: CardFieldValues,
        direction: ReviewDirection
    ) {
        let rawPrompt = direction == .forward ? blueprint.front : blueprint.back
        let rawAnswer = direction == .forward ? blueprint.back : blueprint.front

        self.promptFace = rawPrompt.promptProjection
        self.answerFace = rawAnswer
        self.acceptedAnswers = rawAnswer.acceptedAnswerKeys.compactMap { key in
            let text = values[key]?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        self.promptSpeech = rawPrompt.speech(from: values)
        self.answerSpeech = rawAnswer.speech(from: values)
    }
}

public enum TypedAnswerEvaluator {
    public static func isCorrect(_ guess: String, acceptedAnswers: [String]) -> Bool {
        let normalizedGuess = normalize(guess)
        guard !normalizedGuess.isEmpty else { return false }
        return acceptedAnswers.contains { normalize($0) == normalizedGuess }
    }

    /// Case, surrounding punctuation and repeated whitespace are presentation
    /// details. Serbian diacritics are intentionally preserved: `c`, `č` and
    /// `ć` are different letters and must not be graded as interchangeable.
    public static func normalize(_ text: String) -> String {
        let punctuation = CharacterSet.punctuationCharacters.union(.symbols)
        let scalars = text.precomposedStringWithCanonicalMapping.unicodeScalars.map { scalar -> String in
            punctuation.contains(scalar) ? " " : String(scalar)
        }.joined()
        return scalars
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

private extension CardFace {
    var promptProjection: CardFace {
        CardFace(
            fieldKeys: promptFieldKeys ?? fieldKeys,
            answerFieldKeys: answerFieldKeys,
            speechFieldKeys: speechFieldKeys,
            speechLanguageCode: speechLanguageCode
        )
    }

    var acceptedAnswerKeys: [String] { answerFieldKeys ?? fieldKeys }

    func speech(from values: CardFieldValues) -> StudyCardPresentation.Speech? {
        guard let speechLanguageCode else { return nil }
        let text = speechFieldKeys.compactMap { key -> String? in
            let value = values[key]?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return value.isEmpty ? nil : value
        }.joined(separator: "\n")
        guard !text.isEmpty else { return nil }
        return .init(text: text, languageCode: speechLanguageCode)
    }
}
