import Foundation
import RecallCore

/// Пресеты на базе SM-2: та же проверенная математика интервалов, отличается только
/// конфиг по умолчанию. Делегируют всю логику в `SM2Scheduler`, поэтому новый пресет —
/// это лишь новый identifier + настроенный defaultConfig (никакого дублирования).

/// Ключи конфига SM-2 (контракт между пресетами и `SM2Scheduler`).
private enum SM2ConfigKey {
    static let learningSteps = "learningSteps"
    static let relearningSteps = "relearningSteps"
    static let graduatingInterval = "graduatingIntervalDays"
    static let easyInterval = "easyIntervalDays"
    static let masteredThreshold = "masteredThresholdDays"
    static let maxInterval = "maxIntervalDays"
    static let startingEase = "startingEase"
}

/// «Language learning» — частый ранний показ новых слов, затем растущие интервалы.
public struct LanguageLearningScheduler: Scheduler {
    public let identifier: SchedulerIdentifier = .language
    public let displayName = "Language learning"
    public let explanation = """
    Вариация интервального повторения для заучивания новых слов: свежие карточки \
    показываются часто (несколько коротких шагов), затем интервалы растут, чтобы \
    закрепить слово надолго.
    """

    private let core = SM2Scheduler()
    public init() {}

    public var defaultConfig: SchedulerConfig {
        var c = core.defaultConfig
        c.intervals[SM2ConfigKey.learningSteps] = [60, 600, 3_600]   // 1m, 10m, 1h
        c.intervals[SM2ConfigKey.relearningSteps] = [600]
        c.values[SM2ConfigKey.graduatingInterval] = 1
        c.values[SM2ConfigKey.easyInterval] = 3
        return c
    }
    public var configSchema: SchedulerConfigSchema { core.configSchema }
    public func newReviewState(now: Date) -> ReviewStateSnapshot { core.newReviewState(now: now) }
    public func apply(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        core.apply(rating: rating, to: state, config: config, now: now)
    }
    public func previewIntervals(for state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> [Rating: TimeInterval] {
        core.previewIntervals(for: state, config: config, now: now)
    }
}

/// «Problem solving» — для математики и точных наук: задача решается минуты, а не секунды,
/// поэтому повторов меньше и они разнесены дальше (перерешать завтра, затем интервалы растут).
public struct MathLearningScheduler: Scheduler {
    public let identifier: SchedulerIdentifier = .math
    public let displayName = "Problem solving"
    public let explanation = """
    Пресет для задач по математике и точным наукам: короткий разбор сразу, \
    перерешивание на следующий день, затем растущие интервалы. Меньше повторов — \
    каждый повтор дороже по времени.
    """

    private let core = SM2Scheduler()
    public init() {}

    public var defaultConfig: SchedulerConfig {
        var c = core.defaultConfig
        c.intervals[SM2ConfigKey.learningSteps] = [600, 86_400]   // 10m, 1d — перерешать завтра
        c.intervals[SM2ConfigKey.relearningSteps] = [1_200]       // 20m на повторный разбор
        c.values[SM2ConfigKey.graduatingInterval] = 3
        c.values[SM2ConfigKey.easyInterval] = 5
        c.values[SM2ConfigKey.startingEase] = 2.2                 // интервалы растут медленнее
        return c
    }
    public var configSchema: SchedulerConfigSchema { core.configSchema }
    public func newReviewState(now: Date) -> ReviewStateSnapshot {
        var state = core.newReviewState(now: now)
        state.easeFactor = defaultConfig.double(SM2ConfigKey.startingEase, default: 2.2)
        return state
    }
    public func apply(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        core.apply(rating: rating, to: state, config: config, now: now)
    }
    public func previewIntervals(for state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> [Rating: TimeInterval] {
        core.previewIntervals(for: state, config: config, now: now)
    }
}

/// «Medical learning» — без переповторов и без долгого горизонта: карточки быстро
/// выпускаются и держатся в коротком интервале (большие объёмы перед экзаменом).
public struct MedicalLearningScheduler: Scheduler {
    public let identifier: SchedulerIdentifier = .medical
    public let displayName = "Medical learning"
    public let explanation = """
    Пресет интервального повторения по практикам сильных студентов-медиков: \
    снимает дневные лимиты и не переповторяет карточки, помогая покрыть большой \
    объём материала за короткий срок.
    """

    private let core = SM2Scheduler()
    public init() {}

    public var defaultConfig: SchedulerConfig {
        var c = core.defaultConfig
        c.intervals[SM2ConfigKey.learningSteps] = [600]      // один короткий шаг — без переповтора
        c.intervals[SM2ConfigKey.relearningSteps] = [600]
        c.values[SM2ConfigKey.graduatingInterval] = 1
        c.values[SM2ConfigKey.easyInterval] = 4
        c.values[SM2ConfigKey.maxInterval] = 90              // короткий горизонт (экзамен)
        return c
    }
    public var configSchema: SchedulerConfigSchema { core.configSchema }
    public func newReviewState(now: Date) -> ReviewStateSnapshot { core.newReviewState(now: now) }
    public func apply(rating: Rating, to state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> ReviewStateSnapshot {
        core.apply(rating: rating, to: state, config: config, now: now)
    }
    public func previewIntervals(for state: ReviewStateSnapshot, config: SchedulerConfig, now: Date) -> [Rating: TimeInterval] {
        core.previewIntervals(for: state, config: config, now: now)
    }
}
