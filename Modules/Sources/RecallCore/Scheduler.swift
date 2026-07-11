import Foundation

/// Типобезопасный идентификатор алгоритма (хранится в Deck.schedulerType).
public struct SchedulerIdentifier: RawRepresentable, Hashable, Codable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ value: String) { self.rawValue = value }
    public init(stringLiteral value: String) { self.rawValue = value }
}

public extension SchedulerIdentifier {
    static let sm2: SchedulerIdentifier = "sm2"
    static let fastReview: SchedulerIdentifier = "fastReview"
    static let fsrs: SchedulerIdentifier = "fsrs"
    static let language: SchedulerIdentifier = "language"
    static let medical: SchedulerIdentifier = "medical"
    static let math: SchedulerIdentifier = "math"
}

/// Параметры алгоритма, сериализуемые в JSON и хранимые в Deck.schedulerConfig.
/// Намеренно generic: каждый планировщик определяет собственный набор ключей.
public struct SchedulerConfig: Codable, Sendable, Equatable {
    /// Скалярные параметры (ease, множители, лимиты).
    public var values: [String: Double]
    /// Списочные параметры (напр. learning-шаги в секундах).
    public var intervals: [String: [Double]]

    public init(values: [String: Double] = [:], intervals: [String: [Double]] = [:]) {
        self.values = values
        self.intervals = intervals
    }

    public subscript(_ key: String) -> Double? {
        get { values[key] }
        set { values[key] = newValue }
    }

    public func double(_ key: String, default fallback: Double) -> Double {
        values[key] ?? fallback
    }

    /// Списочный параметр. Пустой сохранённый список трактуется как «нет значения»
    /// и заменяется дефолтом — планировщики индексируют шаги напрямую (`steps[0]`),
    /// поэтому список learning/relearning-шагов никогда не должен быть пустым.
    public func list(_ key: String, default fallback: [Double]) -> [Double] {
        guard let value = intervals[key], !value.isEmpty else { return fallback }
        return value
    }
}

/// Описание настраиваемого поля конфигурации — для будущего UI настроек алгоритма.
public struct SchedulerConfigField: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable {
        case number(min: Double, max: Double, step: Double)
        case duration            // секунды, рендерится как 1m / 1h / 4d
        case durationList        // список секунд (learning steps)
    }
    public let key: String
    public let displayName: String
    public let kind: Kind

    public var id: String { key }

    public init(key: String, displayName: String, kind: Kind) {
        self.key = key
        self.displayName = displayName
        self.kind = kind
    }
}

public struct SchedulerConfigSchema: Sendable, Equatable {
    public let fields: [SchedulerConfigField]
    public init(fields: [SchedulerConfigField]) { self.fields = fields }
}

/// Контракт планировщика интервальных повторений.
///
/// Движок учёбы и UI работают только через этот протокол и не знают деталей
/// конкретного алгоритма. Новый алгоритм = новая реализация + регистрация
/// в `SchedulerRegistry`. Все методы — чистые функции над `ReviewStateSnapshot`,
/// поэтому полностью покрываются юнит-тестами.
public protocol Scheduler: Sendable {
    var identifier: SchedulerIdentifier { get }
    var displayName: String { get }
    /// Короткое объяснение для экрана «Learning algorithm».
    var explanation: String { get }

    /// Конфиг по умолчанию для новой колоды.
    var defaultConfig: SchedulerConfig { get }
    /// Описание настраиваемых параметров (для UI).
    var configSchema: SchedulerConfigSchema { get }

    /// Состояние для только что созданной карточки (ещё не изучалась).
    func newReviewState(now: Date) -> ReviewStateSnapshot

    /// Новое состояние на основе текущего и поставленной оценки.
    func apply(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot

    /// Интервалы для 4 кнопок до ответа (что будет, если нажать Again/Hard/Good/Easy).
    func previewIntervals(for state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> [Rating: TimeInterval]

    /// «Созрела» ли карточка к показу на указанную дату.
    func isDue(_ state: ReviewStateSnapshot, on date: Date) -> Bool

    /// Дозируется ли ввод новых карточек дневным лимитом колоды
    /// (`newCardsPerDayLimit`). Режимы без расписания (cram) возвращают false —
    /// их новые карточки доступны сразу все, лимит к ним не применяется.
    var metersNewCards: Bool { get }
}

public extension Scheduler {
    func isDue(_ state: ReviewStateSnapshot, on date: Date) -> Bool {
        state.dueDate <= date
    }

    /// По умолчанию новые карточки дозируются дневным лимитом колоды.
    var metersNewCards: Bool { true }
}
