import SwiftUI

/// Главная кнопка действия (Study cards). Liquid Glass prominent с акцентным тинтом.
public struct PrimaryActionButton: View {
    let title: String
    var systemImage: String?
    var tint: Color
    var action: () -> Void

    public init(_ title: String, systemImage: String? = nil, tint: Color = .dsAccent, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.xs) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).font(.system(size: 18, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DS.Spacing.m)
        }
        .buttonStyle(.glassProminent)
        .tint(tint)
    }
}

/// Плавающая стеклянная пилюля (Add cards). Стекло на управляющем слое поверх контента.
public struct FloatingGlassButton: View {
    let title: String
    var systemImage: String?
    var action: () -> Void

    public init(_ title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.xs) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).font(.system(size: 17, weight: .semibold))
            }
            .padding(.horizontal, DS.Spacing.xl)
            .padding(.vertical, DS.Spacing.s)
        }
        .buttonStyle(.glass)
    }
}

/// Стеклянная иконочная кнопка (тулбар/действия). Текстовая метка обязательна:
/// визуально скрыта (.iconOnly), но VoiceOver читает её — иконка сама по себе нема.
public struct GlassIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    var action: () -> Void

    public init(_ systemImage: String, accessibilityLabel: String, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label(accessibilityLabel, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.glass)
    }
}
