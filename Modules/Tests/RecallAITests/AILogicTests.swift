import Testing
import Foundation
@testable import RecallAI
import RecallCore

@Suite("AI configuration")
struct AIConfigurationTests {
    @Test("DeepSeek Flash 0731 is the exact default generation model")
    func exactDefaultModel() {
        #expect(AIConfiguration.defaultChatModel == "deepseek/deepseek-v4-flash-0731")
        #expect(AIConfiguration.defaultReasoningEffort == "high")
    }
}

@Suite("OpenRouter structured generation request")
struct OpenRouterRequestTests {
    @Test("Serbian fields become a strict dynamic JSON schema")
    func strictSerbianSchema() throws {
        let fields = NoteTypeBlueprint.serbianTravel.fields
        let body = OpenRouterClient.makeChatRequestBody(
            model: AIConfiguration.defaultChatModel,
            reasoningEffort: AIConfiguration.defaultReasoningEffort,
            system: "system",
            user: "user",
            fields: fields,
            temperature: 0.4
        )

        #expect(body["model"] as? String == "deepseek/deepseek-v4-flash-0731")
        #expect(JSONSerialization.isValidJSONObject(body))
        let reasoning = try #require(body["reasoning"] as? [String: Any])
        #expect(reasoning["effort"] as? String == "high")
        let provider = try #require(body["provider"] as? [String: Any])
        #expect(provider["require_parameters"] as? Bool == true)
        #expect(provider["zdr"] as? Bool == true)
        #expect(provider["data_collection"] as? String == "deny")

        let responseFormat = try #require(body["response_format"] as? [String: Any])
        #expect(responseFormat["type"] as? String == "json_schema")
        let jsonSchema = try #require(responseFormat["json_schema"] as? [String: Any])
        #expect(jsonSchema["strict"] as? Bool == true)

        let root = try #require(jsonSchema["schema"] as? [String: Any])
        #expect(root["additionalProperties"] as? Bool == false)
        #expect(root["required"] as? [String] == ["cards"])
        let rootProperties = try #require(root["properties"] as? [String: Any])
        let cards = try #require(rootProperties["cards"] as? [String: Any])
        #expect(cards["type"] as? String == "array")
        #expect(cards["minItems"] as? Int == 1)

        let row = try #require(cards["items"] as? [String: Any])
        #expect(row["additionalProperties"] as? Bool == false)
        #expect(row["required"] as? [String] == ["fields"])
        let rowProperties = try #require(row["properties"] as? [String: Any])
        let fieldObject = try #require(rowProperties["fields"] as? [String: Any])
        #expect(fieldObject["additionalProperties"] as? Bool == false)
        #expect(fieldObject["required"] as? [String] == fields.map(\.key))

        let fieldProperties = try #require(fieldObject["properties"] as? [String: Any])
        #expect(Set(fieldProperties.keys) == Set(fields.map(\.key)))
        let pronunciation = try #require(fieldProperties["pronunciation"] as? [String: Any])
        #expect(pronunciation["type"] as? String == "string")
        #expect(pronunciation["minLength"] as? Int == 1)
        #expect(
            (pronunciation["description"] as? String)?
                .localizedCaseInsensitiveContains("stress") == true
        )
        #expect(pronunciation["pattern"] == nil)
    }

    @Test("Transcription requests enforce the same no-retention policy")
    func transcriptionPrivacyRouting() throws {
        let body = OpenRouterClient.makeTranscriptionRequestBody(
            model: "openai/whisper-large-v3-turbo",
            audio: Data([0x01, 0x02]),
            format: "m4a",
            language: "sr"
        )

        let provider = try #require(body["provider"] as? [String: Any])
        #expect(provider["zdr"] as? Bool == true)
        #expect(provider["data_collection"] as? String == "deny")
        #expect(body["language"] as? String == "sr")
    }
}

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

    @Test("Structured generation rejects outer Markdown fences")
    func rejectsStructuredOuterFences() {
        let fenced = """
        ```json
        {"cards":[{"fields":{
          "cueRU":"Повторите, пожалуйста.",
          "cueEN":"Please repeat.",
          "serbianCyrillic":"Поновите, молим вас.",
          "serbianLatin":"Ponovite, molim vas.",
          "pronunciation":"Понови́те, мо́лим вас.",
          "usage":"Вежливая нейтральная просьба."
        }}]}
        ```
        """

        do {
            _ = try AIPrompts.parseCards(
                from: fenced,
                fields: NoteTypeBlueprint.serbianTravel.fields
            )
            Issue.record("Expected outer Markdown fences to fail")
        } catch let error as AIError {
            #expect(error.errorDescription?.localizedCaseInsensitiveContains("fences") == true)
        } catch {
            Issue.record("Expected AIError, got \(error)")
        }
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

    @Test("Serbian generation requires both learner languages and a detailed answer")
    func serbianTravelRequiresEveryField() {
        let fields = NoteTypeBlueprint.serbianTravel.fields
        #expect(fields.map(\.key) == [
            "cueRU", "cueEN", "serbianCyrillic", "serbianLatin", "pronunciation", "usage",
        ])
        #expect(fields.allSatisfy { $0.isRequired })
    }

    @Test("Prompt allows safe inline Markdown but forbids wrappers and HTML")
    func promptFormattingContract() {
        let prompt = AIPrompts.system(fields: NoteTypeBlueprint.serbianTravel.fields)

        #expect(prompt.contains("**bold**"))
        #expect(prompt.contains("_italic_"))
        #expect(prompt.contains("***bold italic***"))
        #expect(prompt.localizedCaseInsensitiveContains("inside string values"))
        #expect(prompt.localizedCaseInsensitiveContains("no outer markdown fences"))
        #expect(prompt.localizedCaseInsensitiveContains("no HTML"))
    }

    @Test("Serbian pronunciation must be a Russian reading hint with marked stress")
    func promptPronunciationContract() {
        let prompt = AIPrompts.system(fields: NoteTypeBlueprint.serbianTravel.fields)

        #expect(prompt.localizedCaseInsensitiveContains("Russian Cyrillic"))
        #expect(prompt.localizedCaseInsensitiveContains("combining acute"))
        #expect(prompt.contains("Мо́лим вас, понови́те"))
        #expect(prompt.localizedCaseInsensitiveContains("do not merely copy"))
        #expect(prompt.localizedCaseInsensitiveContains("never translate"))
        #expect(prompt.localizedCaseInsensitiveContains("usage/context in Russian"))
    }

    @Test("A partial Serbian row fails instead of being saved")
    func rejectsPartialSerbianRow() {
        let json = """
        {"cards":[{"fields":{
          "cueRU":"Не могли бы вы повторить?",
          "cueEN":"Could you repeat that?",
          "serbianCyrillic":"Можете ли да поновите?",
          "serbianLatin":"Možete li da ponovite?",
          "pronunciation":"Мо́жете ли да понови́те?"
        }}]}
        """

        do {
            _ = try AIPrompts.parseCards(from: json, fields: NoteTypeBlueprint.serbianTravel.fields)
            Issue.record("Expected an incomplete Serbian card to fail")
        } catch let error as AIError {
            #expect(error.errorDescription?.contains("usage") == true)
        } catch {
            Issue.record("Expected AIError, got \(error)")
        }
    }

    @Test("Every malformed row fails the whole response instead of being dropped")
    func rejectsOneMalformedRowAmongValidRows() {
        let json = """
        {"cards":[
          {"fields":{"front":"Question","back":"Answer"}},
          {"fields":{"front":"Incomplete","back":"  "}}
        ]}
        """

        do {
            _ = try AIPrompts.parseCards(from: json)
            Issue.record("Expected the malformed second card to fail the response")
        } catch let error as AIError {
            #expect(error.errorDescription?.contains("Card 2") == true)
        } catch {
            Issue.record("Expected AIError, got \(error)")
        }
    }

    @Test("Serbian pronunciation without a stress mark is rejected")
    func rejectsUnmarkedSerbianPronunciation() {
        let json = """
        {"cards":[{"fields":{
          "cueRU":"Не могли бы вы повторить?",
          "cueEN":"Could you repeat that?",
          "serbianCyrillic":"Можете ли да поновите?",
          "serbianLatin":"Možete li da ponovite?",
          "pronunciation":"Можете ли да поновите?",
          "usage":"Вежливая просьба в формальной ситуации."
        }}]}
        """

        do {
            _ = try AIPrompts.parseCards(from: json, fields: NoteTypeBlueprint.serbianTravel.fields)
            Issue.record("Expected an unmarked pronunciation hint to fail")
        } catch let error as AIError {
            #expect(error.errorDescription?.localizedCaseInsensitiveContains("stress") == true)
        } catch {
            Issue.record("Expected AIError, got \(error)")
        }
    }

    @Test("A Russian translation cannot masquerade as Serbian pronunciation")
    func rejectsTranslatedSerbianPronunciation() {
        let json = """
        {"cards":[{"fields":{
          "cueRU":"Пожалуйста, повторите.",
          "cueEN":"Please repeat.",
          "serbianCyrillic":"Молим вас, поновите.",
          "serbianLatin":"Molim vas, ponovite.",
          "pronunciation":"Пожа́луйста, повтори́те.",
          "usage":"Формальная вежливая просьба."
        }}]}
        """

        do {
            _ = try AIPrompts.parseCards(
                from: json,
                fields: NoteTypeBlueprint.serbianTravel.fields
            )
            Issue.record("Expected a translated pronunciation field to fail")
        } catch let error as AIError {
            #expect(error.errorDescription?.localizedCaseInsensitiveContains("translation") == true)
        } catch {
            Issue.record("Expected AIError, got \(error)")
        }
    }

    @Test("A complete stressed Serbian row is accepted")
    func acceptsCompleteSerbianRow() throws {
        let json = """
        {"cards":[{"fields":{
          "cueRU":"Не могли бы вы повторить?",
          "cueEN":"Could you repeat that?",
          "serbianCyrillic":"Можете ли да поновите?",
          "serbianLatin":"Možete li da ponovite?",
          "pronunciation":"Мо́жете ли да понови́те?",
          "usage":"Вежливая просьба в формальной ситуации."
        }}]}
        """

        let cards = try AIPrompts.parseCards(
            from: json,
            fields: NoteTypeBlueprint.serbianTravel.fields
        )
        #expect(cards.count == 1)
        #expect(cards[0].fields["serbianLatin"] == "Možete li da ponovite?")
        #expect(cards[0].fields["pronunciation"] == "Мо́жете ли да понови́те?")
    }

    @Test("Safe inline Markdown is preserved inside field values")
    func preservesSafeInlineMarkdown() throws {
        let json = #"{"cards":[{"fields":{"front":"**Important** term","back":"Use _carefully_ and ***remember this***."}}]}"#
        let cards = try AIPrompts.parseCards(from: json)

        #expect(cards[0].front == "**Important** term")
        #expect(cards[0].back == "Use _carefully_ and ***remember this***.")
    }

    @Test("HTML inside a generated field is rejected")
    func rejectsHTML() {
        let json = #"{"cards":[{"fields":{"front":"Question","back":"<b>Unsafe</b>"}}]}"#

        do {
            _ = try AIPrompts.parseCards(from: json)
            Issue.record("Expected HTML to fail")
        } catch let error as AIError {
            #expect(error.errorDescription?.contains("HTML") == true)
        } catch {
            Issue.record("Expected AIError, got \(error)")
        }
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
