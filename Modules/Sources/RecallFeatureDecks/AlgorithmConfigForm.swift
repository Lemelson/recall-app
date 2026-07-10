import SwiftUI
import RecallCore
import RecallDesignSystem

/// Форма настроек алгоритма, генерируемая из `Scheduler.configSchema`.
/// Рендер по виду поля (число / длительность / список длительностей); перед
/// сохранением ввод разбирается, проверяется по min/max схемы и прогоняется
/// round-trip через JSON-кодек конфига — тот же путь, каким конфиг живёт
/// в `Deck.schedulerConfig`. Невалидный ввод даёт inline-ошибку и не сохраняется.
/// Новый планировщик получает этот UI бесплатно — достаточно объявить схему.
struct AlgorithmConfigForm: View {
    let scheduler: any Scheduler
    var onSave: (SchedulerConfig) -> Void

    /// Конфиг на момент открытия: неизвестные схеме ключи сохраняются как есть.
    private let initial: SchedulerConfig
    @State private var texts: [String: String]
    @State private var errorMessage: String?
    @State private var saved = false

    init(scheduler: any Scheduler, config: SchedulerConfig, onSave: @escaping (SchedulerConfig) -> Void) {
        self.scheduler = scheduler
        self.onSave = onSave
        // Пустой сохранённый конфиг означает «дефолты планировщика» (см. SchedulingService).
        self.initial = config.values.isEmpty ? scheduler.defaultConfig : config
        _texts = State(initialValue: Self.initialTexts(for: scheduler, config: config))
    }

    private var schema: SchedulerConfigSchema { scheduler.configSchema }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            if schema.fields.isEmpty {
                Text("This algorithm has no adjustable settings.")
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)
            } else {
                ForEach(schema.fields) { field in
                    row(for: field)
                }

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsError)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: DS.Spacing.m) {
                    Button(action: save) {
                        Label(saved ? "Saved" : "Save settings", systemImage: saved ? "checkmark" : "square.and.arrow.down")
                            .font(.dsCaption)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(saved ? .dsSuccess : .dsAccent)

                    Button(action: resetToDefaults) {
                        Label("Reset to defaults", systemImage: "arrow.counterclockwise")
                            .font(.dsCaption)
                    }
                    .buttonStyle(.glass)
                    .tint(.dsTextSecondary)
                }
            }
        }
        .onChange(of: texts) {
            // Правка после сохранения возвращает кнопку в исходное состояние.
            withAnimation(DS.Motion.snappy) { saved = false }
        }
    }

    // MARK: Рендер полей

    @ViewBuilder
    private func row(for field: SchedulerConfigField) -> some View {
        switch field.kind {
        case .number(let min, let max, let step):
            numberRow(field, min: min, max: max, step: step)
        case .duration:
            textRow(field, caption: "Duration like “10m”, “2h” or “4d”. Plain numbers are minutes.")
        case .durationList:
            textRow(field, caption: "Steps like “1m 15m”, separated by spaces. Plain numbers are minutes.")
        }
    }

    private func numberRow(_ field: SchedulerConfigField, min: Double, max: Double, step: Double) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            HStack(spacing: DS.Spacing.s) {
                Text(field.displayName)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextPrimary)
                Spacer(minLength: DS.Spacing.s)
                TextField("", text: binding(for: field.key))
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextPrimary)
                    .multilineTextAlignment(.trailing)
                    .numbersAndPunctuationKeyboard()
                    .frame(width: 72)
                    .padding(.vertical, 6)
                    .padding(.horizontal, DS.Spacing.xs)
                    .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                Stepper("", onIncrement: { bump(field.key, by: step, min: min, max: max) },
                            onDecrement: { bump(field.key, by: -step, min: min, max: max) })
                    .labelsHidden()
            }
            Text("\(Self.formatNumber(min))–\(Self.formatNumber(max))")
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextTertiary)
        }
    }

    private func textRow(_ field: SchedulerConfigField, caption: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(field.displayName)
                .font(.dsBody)
                .foregroundStyle(Color.dsTextPrimary)
            TextField("", text: binding(for: field.key))
                .font(.dsBody)
                .foregroundStyle(Color.dsTextPrimary)
                .autocorrectionDisabled()
                .noAutocapitalization()
                .numbersAndPunctuationKeyboard()
                .padding(.vertical, 8)
                .padding(.horizontal, DS.Spacing.s)
                .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
            Text(caption)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextTertiary)
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { texts[key] ?? "" },
            set: { texts[key] = $0 }
        )
    }

    private func bump(_ key: String, by delta: Double, min: Double, max: Double) {
        let current = Self.parseNumber(texts[key] ?? "") ?? min
        let next = Swift.min(max, Swift.max(min, current + delta))
        texts[key] = Self.formatNumber(next)
    }

    // MARK: Сохранение и валидация

    private func save() {
        guard let config = validatedConfig() else { return }
        withAnimation(DS.Motion.snappy) {
            errorMessage = nil
            saved = true
        }
        onSave(config)
    }

    private func resetToDefaults() {
        withAnimation(DS.Motion.snappy) {
            errorMessage = nil
            texts = Self.initialTexts(for: scheduler, config: scheduler.defaultConfig)
        }
    }

    /// Разбор всех полей + round-trip через JSON-кодек. nil — ввод невалиден
    /// (ошибка уже показана), сохранять нечего.
    private func validatedConfig() -> SchedulerConfig? {
        var config = initial
        for field in schema.fields {
            let text = texts[field.key] ?? ""
            switch field.kind {
            case .number(let min, let max, _):
                guard let value = Self.parseNumber(text) else {
                    return fail("“\(field.displayName)” must be a number.")
                }
                guard value >= min, value <= max else {
                    return fail("“\(field.displayName)” must be between \(Self.formatNumber(min)) and \(Self.formatNumber(max)).")
                }
                config.values[field.key] = value

            case .duration:
                guard let seconds = IntervalFormatter.parseShort(text), seconds > 0 else {
                    return fail("“\(field.displayName)” must be a duration like “10m” or “4d”.")
                }
                config.values[field.key] = seconds

            case .durationList:
                let parts = text.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
                let seconds = parts.compactMap(IntervalFormatter.parseShort)
                guard !parts.isEmpty, seconds.count == parts.count, seconds.allSatisfy({ $0 > 0 }) else {
                    return fail("“\(field.displayName)” needs at least one step like “1m 15m”.")
                }
                config.intervals[field.key] = seconds
            }
        }

        // Round-trip через кодек конфига: Deck.schedulerConfig хранится как JSON,
        // и планировщик читает его тем же декодером. Если конфиг не переживает
        // encode→decode без потерь — не сохраняем.
        guard let data = try? JSONEncoder().encode(config),
              let decoded = try? JSONDecoder().decode(SchedulerConfig.self, from: data),
              decoded == config else {
            return fail("These settings can’t be stored. Check the values and try again.")
        }
        return config
    }

    private func fail(_ message: String) -> SchedulerConfig? {
        withAnimation(DS.Motion.snappy) { errorMessage = message }
        return nil
    }

    // MARK: Текстовое представление

    private static func initialTexts(for scheduler: any Scheduler, config: SchedulerConfig) -> [String: String] {
        let defaults = scheduler.defaultConfig
        var result: [String: String] = [:]
        for field in scheduler.configSchema.fields {
            switch field.kind {
            case .number:
                let value = config.values[field.key] ?? defaults.values[field.key] ?? 0
                result[field.key] = formatNumber(value)
            case .duration:
                let value = config.values[field.key] ?? defaults.values[field.key] ?? 60
                result[field.key] = formatDuration(value)
            case .durationList:
                let list = config.list(field.key, default: defaults.intervals[field.key] ?? [60])
                result[field.key] = list.map(formatDuration).joined(separator: " ")
            }
        }
        return result
    }

    /// Точное (без округления) представление длительности: крупнейшая единица,
    /// делящая значение нацело, иначе секунды. Display→parse не меняет значение —
    /// в отличие от IntervalFormatter.short, который округляет (90s → «2m»).
    private static func formatDuration(_ seconds: TimeInterval) -> String {
        let whole = seconds.rounded()
        let units: [(suffix: String, size: Double)] = [("d", 86_400), ("h", 3_600), ("m", 60)]
        for (suffix, size) in units where whole >= size && whole.truncatingRemainder(dividingBy: size) == 0 {
            return "\(Int(whole / size))\(suffix)"
        }
        return "\(Int(whole))s"
    }

    private static func formatNumber(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.2f", value)
    }

    private static func parseNumber(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }
}
