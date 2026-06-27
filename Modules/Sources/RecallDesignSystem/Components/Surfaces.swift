import SwiftUI

/// Плоская непрозрачная карточка-контейнер для контента (НЕ стекло — ради читаемости).
public struct RecallCardModifier: ViewModifier {
    var padding: CGFloat
    var fill: Color
    var cornerRadius: CGFloat

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(fill, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

public extension View {
    /// Контентная карточка на плоской поверхности.
    func recallCard(
        padding: CGFloat = DS.Spacing.m,
        fill: Color = .dsSurface,
        cornerRadius: CGFloat = DS.Radius.card
    ) -> some View {
        modifier(RecallCardModifier(padding: padding, fill: fill, cornerRadius: cornerRadius))
    }

    /// Фон экрана (тёмный нейтральный).
    func recallScreenBackground() -> some View {
        background(Color.dsBackground.ignoresSafeArea())
    }
}

/// Заголовок секции с опциональным trailing-контентом.
public struct SectionHeader<Trailing: View>: View {
    let title: String
    let trailing: Trailing

    public init(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.dsSectionTitle)
                .foregroundStyle(Color.dsTextPrimary)
            Spacer(minLength: DS.Spacing.s)
            trailing
        }
    }
}
