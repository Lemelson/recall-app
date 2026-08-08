import Foundation

public enum AIError: Error, LocalizedError, Sendable {
    case notConfigured
    case invalidResponse
    case http(status: Int, message: String)
    case decoding(String)
    case invalidCard(index: Int, reason: String)
    case empty

    public var errorDescription: String? {
        switch self {
        case .notConfigured: return "AI is not configured. Add your OpenRouter key."
        case .invalidResponse: return "The AI service returned an unexpected response."
        case .http(let status, let message): return "AI request failed (\(status)). \(message)"
        case .decoding(let detail): return "Couldn't read the AI response. \(detail)"
        case .invalidCard(let index, let reason): return "Card \(index) is invalid: \(reason)"
        case .empty: return "The AI returned no content."
        }
    }
}

/// Результат запроса с учётом расхода (для пер-юзер статистики и лимитов).
public struct AIUsageStat: Sendable, Equatable {
    public var totalTokens: Int
    public var seconds: Double
    public init(totalTokens: Int = 0, seconds: Double = 0) {
        self.totalTokens = totalTokens
        self.seconds = seconds
    }
}

/// Низкоуровневый клиент OpenRouter: chat-completions (DeepSeek) и audio/transcriptions (Whisper).
/// OpenAI-совместимый REST; единственный ключ — из `AIConfiguration`.
public struct OpenRouterClient: Sendable {
    private let config: AIConfiguration
    private let session: URLSession
    private let base = URL(string: "https://openrouter.ai/api/v1")!

    public init(config: AIConfiguration = .shared, session: URLSession = .shared) {
        self.config = config
        self.session = session
    }

    // MARK: Chat completion (JSON-режим)

    public struct ChatResult: Sendable {
        public let content: String
        public let usage: AIUsageStat
    }

    /// Backward-compatible Basic-card request.
    public func chatJSON(system: String, user: String, temperature: Double = 0.4) async throws -> ChatResult {
        try await chatJSON(
            system: system,
            user: user,
            fields: [
                GenerationField(key: "front", displayName: "Front", isRequired: true),
                GenerationField(key: "back", displayName: "Back", isRequired: true),
            ],
            temperature: temperature
        )
    }

    /// Запрос с динамической строгой JSON Schema и reasoning effort из конфигурации.
    public func chatJSON(
        system: String,
        user: String,
        fields: [GenerationField],
        temperature: Double = 0.4
    ) async throws -> ChatResult {
        guard let key = config.apiKey else { throw AIError.notConfigured }

        let body = Self.makeChatRequestBody(
            model: config.chatModel,
            reasoningEffort: config.reasoningEffort,
            system: system,
            user: user,
            fields: fields,
            temperature: temperature
        )
        let data = try await post(path: "chat/completions", body: body, key: key)
        let decoded = try decode(ChatCompletionResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw AIError.empty
        }
        let usage = AIUsageStat(totalTokens: decoded.usage?.total_tokens ?? 0, seconds: 0)
        return ChatResult(content: content, usage: usage)
    }

    static func makeChatRequestBody(
        model: String,
        reasoningEffort: String,
        system: String,
        user: String,
        fields: [GenerationField],
        temperature: Double
    ) -> [String: Any] {
        [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user],
            ],
            "reasoning": ["effort": reasoningEffort],
            "response_format": structuredResponseFormat(fields: fields),
            // Keep user prompts/audio out of provider retention and training.
            // OpenRouter routes only to endpoints that satisfy all three
            // constraints; the selected DeepSeek 0731 model has ZDR endpoints.
            "provider": [
                "require_parameters": true,
                "zdr": true,
                "data_collection": "deny",
            ],
            "temperature": temperature,
            "usage": ["include": true],
        ]
    }

    private static func structuredResponseFormat(fields: [GenerationField]) -> [String: Any] {
        let isSerbianTravel = Set(fields.map(\.key)) == Set([
            "cueRU", "cueEN", "serbianCyrillic", "serbianLatin", "pronunciation", "usage",
        ])
        let fieldProperties = fields.reduce(into: [String: Any]()) { result, field in
            var description = field.displayName
            if let placeholder = field.placeholder {
                description += ": \(placeholder)"
            }
            if isSerbianTravel, field.key == "pronunciation" {
                description += ". Russian Cyrillic reading hint with marked stress."
            }
            let schema: [String: Any] = [
                "type": "string",
                "minLength": 1,
                "description": description,
            ]
            result[field.key] = schema
        }
        let requiredKeys = fields.filter(\.isRequired).map(\.key)
        let fieldObject: [String: Any] = [
            "type": "object",
            "properties": fieldProperties,
            "required": requiredKeys,
            "additionalProperties": false,
        ]
        let row: [String: Any] = [
            "type": "object",
            "properties": [
                "fields": fieldObject,
            ],
            "required": ["fields"],
            "additionalProperties": false,
        ]
        let root: [String: Any] = [
            "type": "object",
            "properties": [
                "cards": [
                    "type": "array",
                    "items": row,
                    "minItems": 1,
                ],
            ],
            "required": ["cards"],
            "additionalProperties": false,
        ]
        return [
            "type": "json_schema",
            "json_schema": [
                "name": "recall_flashcards",
                "strict": true,
                "schema": root,
            ],
        ]
    }

    // MARK: Transcription (Whisper)

    public struct TranscriptionResult: Sendable {
        public let text: String
        public let usage: AIUsageStat
    }

    /// Транскрипция аудио. `format` — расширение контейнера (m4a/wav/mp3…).
    public func transcribe(audio: Data, format: String, language: String? = nil) async throws -> TranscriptionResult {
        guard let key = config.apiKey else { throw AIError.notConfigured }

        let body = Self.makeTranscriptionRequestBody(
            model: config.transcriptionModel,
            audio: audio,
            format: format,
            language: language
        )

        let data = try await post(path: "audio/transcriptions", body: body, key: key)
        let decoded = try decode(TranscriptionResponse.self, from: data)
        return TranscriptionResult(
            text: decoded.text,
            usage: AIUsageStat(totalTokens: decoded.usage?.total_tokens ?? 0, seconds: decoded.usage?.seconds ?? 0)
        )
    }

    static func makeTranscriptionRequestBody(
        model: String,
        audio: Data,
        format: String,
        language: String?
    ) -> [String: Any] {
        var body: [String: Any] = [
            "model": model,
            "input_audio": [
                "data": audio.base64EncodedString(),
                "format": format,
            ],
            "provider": [
                "zdr": true,
                "data_collection": "deny",
            ],
        ]
        if let language { body["language"] = language }
        return body
    }

    // MARK: Transport

    /// One bounded retry for transient failures. No local mutation happens
    /// before a successful response, so repeated output cannot create duplicate
    /// cards; the provider can still account for each network attempt.
    private func post(path: String, body: [String: Any], key: String) async throws -> Data {
        var request = URLRequest(url: base.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Recall", forHTTPHeaderField: "X-Title")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = 90

        do {
            return try await perform(request)
        } catch let error where isTransient(error) {
            try await Task.sleep(for: .seconds(1.5))
            return try await perform(request)
        }
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? decode(ErrorResponse.self, from: data))?.error?.message
                ?? String(data: data, encoding: .utf8)?.prefix(200).description
                ?? ""
            throw AIError.http(status: http.statusCode, message: message)
        }
        return data
    }

    private func isTransient(_ error: Error) -> Bool {
        if case AIError.http(let status, _) = error {
            return status >= 500 || status == 408 || status == 429
        }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .timedOut, .networkConnectionLost, .cannotConnectToHost, .dnsLookupFailed:
                return true
            default:
                return false
            }
        }
        return false
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) }
        catch { throw AIError.decoding(String(describing: error)) }
    }
}

// MARK: - Response DTOs

private struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable { let message: Message }
    struct Message: Decodable { let content: String }
    struct Usage: Decodable { let total_tokens: Int? }
    let choices: [Choice]
    let usage: Usage?
}

private struct TranscriptionResponse: Decodable {
    struct Usage: Decodable { let seconds: Double?; let total_tokens: Int? }
    let text: String
    let usage: Usage?
}

private struct ErrorResponse: Decodable {
    struct Err: Decodable { let message: String? }
    let error: Err?
}
