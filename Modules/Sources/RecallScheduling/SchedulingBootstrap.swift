import RecallCore

/// Регистрация встроенных планировщиков. Вызывается один раз при старте приложения.
/// Добавление нового алгоритма (напр. FSRS) = новая реализация Scheduler + строка здесь.
public enum Schedulers {
    public static func registerBuiltins(into registry: SchedulerRegistry = .shared) {
        registry.register(SM2Scheduler())
        registry.register(FastReviewScheduler())
        registry.register(FSRSScheduler())
        registry.register(LanguageLearningScheduler())
        registry.register(MedicalLearningScheduler())
        registry.register(MathLearningScheduler())
    }
}
