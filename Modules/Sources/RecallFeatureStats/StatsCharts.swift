import SwiftUI
import RecallCore
import RecallDesignSystem

/// Теплокарта активности: недели × дни недели, интенсивность — число повторений.
/// Сверху — метки месяцев, снизу — легенда интенсивности «Less → More».
struct ActivityHeatmap: View {
    let reviewsByDay: [Date: Int]
    var weeks = 16

    private let calendar = Calendar.current
    // Ячейки фиксированные: сетка 16×7 не может переливаться под Dynamic Type,
    // крупный текст обслуживают метки месяцев/легенда и a11y-сводка.
    private let cell: CGFloat = 14
    private let gap: CGFloat = 3

    private var gridWidth: CGFloat {
        CGFloat(weeks) * cell + CGFloat(weeks - 1) * gap
    }

    var body: some View {
        VStack(alignment: .leading, spacing: gap * 2) {
            monthLabels
            HStack(alignment: .top, spacing: gap) {
                ForEach(weekStarts, id: \.self) { weekStart in
                    VStack(spacing: gap) {
                        ForEach(0..<7, id: \.self) { offset in
                            let day = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
                            cellView(for: day)
                        }
                    }
                }
            }
            legend
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Activity over the last \(weeks) weeks")
        .accessibilityValue({
            let total = reviewsByDay.values.reduce(0, +)
            let activeDays = reviewsByDay.values.count { $0 > 0 }
            return "\(total) reviews across \(activeDays) active day\(activeDays == 1 ? "" : "s")"
        }())
    }

    /// Начала недель: от (weeks-1) недель назад до текущей.
    private var weekStarts: [Date] {
        let thisWeek = startOfWeek(for: .now)
        return (0..<weeks).reversed().compactMap {
            calendar.date(byAdding: .weekOfYear, value: -$0, to: thisWeek)
        }
    }

    private func startOfWeek(for date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    // MARK: Метки месяцев

    /// Колонка получает метку, когда месяц её начала недели отличается от
    /// предыдущей колонки (первая колонка метку не берёт — месяц мог начаться
    /// за краем окна). Метки позиционируются offset'ом по ширине колонок.
    private var monthLabelItems: [(offset: Int, title: String)] {
        var items: [(Int, String)] = []
        let starts = weekStarts
        for (index, weekStart) in starts.enumerated() where index > 0 {
            let month = calendar.component(.month, from: weekStart)
            let previous = calendar.component(.month, from: starts[index - 1])
            if month != previous {
                items.append((index, weekStart.formatted(.dateTime.month(.abbreviated))))
            }
        }
        return items
    }

    private var monthLabels: some View {
        ZStack(alignment: .topLeading) {
            // Пустой текст задаёт высоту строки даже без меток.
            Text(" ").font(.caption2).accessibilityHidden(true)
            ForEach(monthLabelItems, id: \.offset) { item in
                Text(item.title)
                    .font(.caption2)
                    .foregroundStyle(Color.dsTextTertiary)
                    .fixedSize()
                    .offset(x: CGFloat(item.offset) * (cell + gap))
            }
        }
        .frame(width: gridWidth, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    // MARK: Легенда интенсивности

    private var legend: some View {
        HStack(spacing: gap) {
            Text("Less").font(.caption2).foregroundStyle(Color.dsTextTertiary)
            // Образцы — по одному из каждого диапазона color(for:).
            ForEach([0, 1, 5, 15], id: \.self) { sample in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(color(for: sample))
                    .frame(width: cell, height: cell)
            }
            Text("More").font(.caption2).foregroundStyle(Color.dsTextTertiary)
        }
        .frame(width: gridWidth, alignment: .trailing)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func cellView(for day: Date) -> some View {
        let isFuture = day > Date.now
        let count = reviewsByDay[calendar.startOfDay(for: day)] ?? 0
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(color(for: count))
            .frame(width: cell, height: cell)
            .opacity(isFuture ? 0 : 1)
    }

    private func color(for count: Int) -> Color {
        switch count {
        case 0:       return .dsSurfaceElevated
        case 1...4:   return .dsLearning.opacity(0.35)
        case 5...14:  return .dsLearning.opacity(0.65)
        default:      return .dsLearning
        }
    }
}

/// Простые вертикальные столбики прогноза на ближайшие дни.
struct ForecastBars: View {
    /// buckets[0] — сегодня (включая просроченные).
    let buckets: [Int]

    private let calendar = Calendar.current
    private var maxValue: Int { max(buckets.max() ?? 0, 1) }

    var body: some View {
        HStack(alignment: .bottom, spacing: DS.Spacing.s) {
            ForEach(buckets.indices, id: \.self) { index in
                VStack(spacing: DS.Spacing.xxs) {
                    Text(buckets[index] == 0 ? " " : "\(buckets[index])")
                        .font(.system(.caption2, design: .rounded, weight: .semibold))
                        .foregroundStyle(Color.dsTextSecondary)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(index == 0 ? Color.dsAccent : Color.dsAccent.opacity(0.45))
                        .frame(height: barHeight(buckets[index]))
                        .frame(maxWidth: .infinity)
                    Text(label(for: index))
                        .font(.system(.caption2, weight: .medium))
                        .foregroundStyle(Color.dsTextTertiary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label(for: index))
                .accessibilityValue("\(buckets[index]) review\(buckets[index] == 1 ? "" : "s") due")
            }
        }
    }

    private func barHeight(_ value: Int) -> CGFloat {
        let minHeight: CGFloat = 4
        let maxHeight: CGFloat = 72
        guard value > 0 else { return minHeight }
        return minHeight + (maxHeight - minHeight) * CGFloat(value) / CGFloat(maxValue)
    }

    private func label(for index: Int) -> String {
        if index == 0 { return "Today" }
        guard let day = calendar.date(byAdding: .day, value: index, to: .now) else { return "" }
        return day.formatted(.dateTime.weekday(.abbreviated))
    }
}

/// Горизонтальная полоска распределения ответов Again/Hard/Good/Easy.
/// Цвета сегментов и легенды — те же Rating.color, что и у кнопок учёбы.
struct RatingBreakdownBar: View {
    let again: Int
    let hard: Int
    let good: Int
    let easy: Int

    private var total: Int { max(again + hard + good + easy, 1) }

    private func count(for rating: Rating) -> Int {
        switch rating {
        case .again: return again
        case .hard:  return hard
        case .good:  return good
        case .easy:  return easy
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(Rating.allCases) { rating in
                        segment(rating.color, count(for: rating), in: proxy.size.width)
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())

            HStack(spacing: DS.Spacing.m) {
                ForEach(Rating.allCases) { rating in
                    legend(rating.title, count(for: rating), rating.color)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Answer breakdown")
        .accessibilityValue("\(again) again, \(hard) hard, \(good) good, \(easy) easy")
    }

    @ViewBuilder
    private func segment(_ color: Color, _ value: Int, in width: CGFloat) -> some View {
        if value > 0 {
            Rectangle()
                .fill(color)
                .frame(width: max(width * CGFloat(value) / CGFloat(total) - 2, 3))
        }
    }

    private func legend(_ title: String, _ value: Int, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(title) \(value)")
                .font(.system(.caption, weight: .medium))
                .foregroundStyle(Color.dsTextSecondary)
        }
    }
}
