import Foundation

/// Типобезопасный id шаблона карточки.
public struct NoteTypeIdentifier: RawRepresentable, Hashable, Codable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ value: String) { self.rawValue = value }
    public init(stringLiteral value: String) { self.rawValue = value }
}

public extension NoteTypeIdentifier {
    static let basic: NoteTypeIdentifier = "basic"
    static let languageTriple: NoteTypeIdentifier = "language.triple"
    static let serbianTravel: NoteTypeIdentifier = "language.serbian.travel"
}

/// Именованное поле шаблона (напр. «Front», «Кириллица», «Произношение»).
public struct FieldDefinition: Sendable, Equatable, Codable, Identifiable {
    public let key: String
    public let displayName: String
    public let isRequired: Bool
    /// Подсказка-плейсхолдер в редакторе.
    public let placeholder: String?

    public var id: String { key }

    public init(key: String, displayName: String, isRequired: Bool = false, placeholder: String? = nil) {
        self.key = key
        self.displayName = displayName
        self.isRequired = isRequired
        self.placeholder = placeholder
    }
}

/// Какие поля показываются на одной стороне карточки и в каком порядке.
public struct CardFace: Sendable, Equatable, Codable {
    public let fieldKeys: [String]
    /// Subset shown when this face is used as the question in a reverse review.
    /// Pronunciation and usage notes can therefore stay on the answer without
    /// leaking the answer when the same face becomes the prompt.
    public let promptFieldKeys: [String]?
    /// Alternative fields accepted by typed-answer mode. Any one exact value is
    /// sufficient (for example Serbian Cyrillic OR Latinica).
    public let answerFieldKeys: [String]?
    /// Fields spoken by the pronunciation button.
    public let speechFieldKeys: [String]
    /// BCP-47 language code used to select an on-device voice.
    public let speechLanguageCode: String?

    public init(
        fieldKeys: [String],
        promptFieldKeys: [String]? = nil,
        answerFieldKeys: [String]? = nil,
        speechFieldKeys: [String] = [],
        speechLanguageCode: String? = nil
    ) {
        self.fieldKeys = fieldKeys
        self.promptFieldKeys = promptFieldKeys
        self.answerFieldKeys = answerFieldKeys
        self.speechFieldKeys = speechFieldKeys
        self.speechLanguageCode = speechLanguageCode
    }
}

/// Гибкий шаблон карточки. Заменяет жёсткое «front/back»: позволяет
/// карточкам иметь произвольный набор полей (Кириллица / Latinica / Произношение).
///
/// В MVP используются встроенные блюпринты из `NoteTypeRegistry`; пользовательские
/// шаблоны (persisted) — на вырост. Расширяемость как у Scheduler/Importer.
public struct NoteTypeBlueprint: Sendable, Equatable, Identifiable {
    public let id: NoteTypeIdentifier
    public let name: String
    public let fields: [FieldDefinition]
    public let front: CardFace
    public let back: CardFace
    public let supportsReverse: Bool

    public init(
        id: NoteTypeIdentifier,
        name: String,
        fields: [FieldDefinition],
        front: CardFace,
        back: CardFace,
        supportsReverse: Bool
    ) {
        self.id = id
        self.name = name
        self.fields = fields
        self.front = front
        self.back = back
        self.supportsReverse = supportsReverse
    }

    public func field(forKey key: String) -> FieldDefinition? {
        fields.first { $0.key == key }
    }

    public var primaryFieldKey: String { fields.first?.key ?? "front" }
}

public extension NoteTypeBlueprint {
    /// Базовый шаблон вопрос-ответ (MVP по умолчанию).
    static let basic = NoteTypeBlueprint(
        id: .basic,
        name: "Basic",
        fields: [
            FieldDefinition(key: "front", displayName: "Front side", isRequired: true, placeholder: "Enter text here"),
            FieldDefinition(key: "back", displayName: "Back side", isRequired: true, placeholder: "Enter text here"),
        ],
        front: CardFace(fieldKeys: ["front"]),
        back: CardFace(fieldKeys: ["back"]),
        supportsReverse: true
    )

    /// Пример «языкового» шаблона из референса: три блока на обороте.
    static let languageTriple = NoteTypeBlueprint(
        id: .languageTriple,
        name: "Language (script + transliteration + pronunciation)",
        fields: [
            FieldDefinition(key: "meaning", displayName: "Meaning", isRequired: true, placeholder: "Значение"),
            FieldDefinition(key: "scriptA", displayName: "Script", isRequired: true, placeholder: "Кириллица"),
            FieldDefinition(key: "scriptB", displayName: "Transliteration", placeholder: "Latinica"),
            FieldDefinition(key: "pronunciation", displayName: "Pronunciation", placeholder: "Произношение"),
        ],
        front: CardFace(fieldKeys: ["meaning"]),
        back: CardFace(fieldKeys: ["scriptA", "scriptB", "pronunciation"]),
        supportsReverse: true
    )

    /// Purpose-built RU/EN → Serbian travel template. The real Serbian scripts
    /// are the answer; the reading hint and usage note are supporting material,
    /// not accepted typed answers and not shown on a reverse prompt.
    static let serbianTravel = NoteTypeBlueprint(
        id: .serbianTravel,
        name: "Serbian travel (RU + EN + pronunciation)",
        fields: [
            FieldDefinition(key: "cueRU", displayName: "По-русски", isRequired: true, placeholder: "Что вы хотите сказать"),
            FieldDefinition(key: "cueEN", displayName: "English", isRequired: true, placeholder: "English meaning"),
            FieldDefinition(key: "serbianCyrillic", displayName: "Сербская кириллица", isRequired: true, placeholder: "Српска ћирилица"),
            FieldDefinition(key: "serbianLatin", displayName: "Latinica", isRequired: true, placeholder: "Srpska latinica"),
            FieldDefinition(key: "pronunciation", displayName: "Подсказка чтения", isRequired: true, placeholder: "Русскими буквами, с отмеченным ударением"),
            FieldDefinition(key: "usage", displayName: "Контекст", isRequired: true, placeholder: "Когда и как употреблять"),
        ],
        front: CardFace(
            fieldKeys: ["cueRU", "cueEN"],
            answerFieldKeys: ["cueRU", "cueEN"]
        ),
        back: CardFace(
            fieldKeys: ["serbianCyrillic", "serbianLatin", "pronunciation", "usage"],
            promptFieldKeys: ["serbianCyrillic", "serbianLatin"],
            answerFieldKeys: ["serbianCyrillic", "serbianLatin"],
            // Latinica is understood by both a native Serbian voice and the
            // Croatian system-voice fallback used on Apple OS releases that
            // do not ship a Serbian voice.
            speechFieldKeys: ["serbianLatin"],
            speechLanguageCode: "sr-RS"
        ),
        supportsReverse: true
    )
}

/// Реестр шаблонов карточек (по аналогии с SchedulerRegistry).
public final class NoteTypeRegistry: @unchecked Sendable {
    public static let shared = NoteTypeRegistry()

    private let lock = NSLock()
    private var storage: [NoteTypeIdentifier: NoteTypeBlueprint] = [:]
    private var order: [NoteTypeIdentifier] = []

    public init() {}

    public func register(_ blueprint: NoteTypeBlueprint) {
        lock.lock(); defer { lock.unlock() }
        if storage[blueprint.id] == nil { order.append(blueprint.id) }
        storage[blueprint.id] = blueprint
    }

    public func blueprint(for id: NoteTypeIdentifier) -> NoteTypeBlueprint? {
        lock.lock(); defer { lock.unlock() }
        return storage[id]
    }

    public func blueprintOrBasic(for id: NoteTypeIdentifier) -> NoteTypeBlueprint {
        blueprint(for: id) ?? .basic
    }

    public var all: [NoteTypeBlueprint] {
        lock.lock(); defer { lock.unlock() }
        return order.compactMap { storage[$0] }
    }

    /// Регистрация встроенных шаблонов. Вызывается на старте приложения.
    public func registerBuiltins() {
        register(.basic)
        register(.languageTriple)
        register(.serbianTravel)
    }
}
