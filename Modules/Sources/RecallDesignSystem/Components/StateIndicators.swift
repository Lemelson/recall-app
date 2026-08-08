import SwiftUI
import RecallCore

/// Колонка статистики «число + подпись» с иконкой состояния (today-разбивка в деталке).
public struct StatColumn: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let value: Int
    let title: String
    let systemImage: String
    let color: Color

    public init(value: Int, title: String, systemImage: String, color: Color) {
        self.value = value
        self.title = title
        self.systemImage = systemImage
        self.color = color
    }

    public var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            HStack(spacing: DS.Spacing.xxs) {
                Image(systemName: systemImage)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)
                Spacer(minLength: DS.Spacing.s)
                Text("\(value)")
                    .font(.dsStatNumber)
                    .foregroundStyle(Color.dsTextPrimary)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        } else {
            VStack(spacing: DS.Spacing.xxs) {
                HStack(spacing: DS.Spacing.xxs) {
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(color)
                    Text("\(value)")
                        .font(.dsStatNumber)
                        .foregroundStyle(Color.dsTextPrimary)
                        .contentTransition(.numericText())
                }
                Text(title)
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Точка-маркер состояния с подписью (легенда прогресс-бара).
public struct StateLegendItem: View {
    let color: Color
    let count: Int
    let title: String

    public init(color: Color, count: Int, title: String) {
        self.color = color
        self.count = count
        self.title = title
    }

    public var body: some View {
        HStack(spacing: DS.Spacing.xxs) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text("\(count)").font(.dsCaption).foregroundStyle(Color.dsTextPrimary)
            Text(title).font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
        }
    }
}

/// Сегментированный прогресс-бар «Cards in deck» по состояниям.
public struct DeckProgressBar: View {
    let notStudied: Int
    let learning: Int
    let mastered: Int

    public init(notStudied: Int, learning: Int, mastered: Int) {
        self.notStudied = notStudied
        self.learning = learning
        self.mastered = mastered
    }

    private var total: Int { max(notStudied + learning + mastered, 1) }

    public var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                segment(width: geo.size.width, count: mastered, color: .dsMastered)
                segment(width: geo.size.width, count: learning, color: .dsLearning)
                segment(width: geo.size.width, count: notStudied, color: .dsNotStudied)
            }
            .clipShape(Capsule())
        }
        .frame(height: 8)
        .background(Color.dsSurfaceElevated, in: Capsule())
    }

    @ViewBuilder
    private func segment(width: CGFloat, count: Int, color: Color) -> some View {
        if count > 0 {
            color.frame(width: max(2, width * CGFloat(count) / CGFloat(total)))
        }
    }
}
