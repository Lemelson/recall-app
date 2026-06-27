import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Тактильная отдача. Класс nonisolated (чтобы значение по умолчанию Environment
/// создавалось вне MainActor), а методы с UIKit-генераторами помечены @MainActor.
@Observable
public final class HapticsService {
    public var isEnabled: Bool

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public enum Impact: Sendable { case light, medium, heavy, soft, rigid }
    public enum Notify: Sendable { case success, warning, error }

    @MainActor
    public func impact(_ style: Impact) {
        guard isEnabled else { return }
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: style.uiStyle)
        generator.impactOccurred()
        #endif
    }

    @MainActor
    public func selection() {
        guard isEnabled else { return }
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    @MainActor
    public func notify(_ type: Notify) {
        guard isEnabled else { return }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(type.uiType)
        #endif
    }
}

#if os(iOS)
private extension HapticsService.Impact {
    var uiStyle: UIImpactFeedbackGenerator.FeedbackStyle {
        switch self {
        case .light: return .light
        case .medium: return .medium
        case .heavy: return .heavy
        case .soft: return .soft
        case .rigid: return .rigid
        }
    }
}

private extension HapticsService.Notify {
    var uiType: UINotificationFeedbackGenerator.FeedbackType {
        switch self {
        case .success: return .success
        case .warning: return .warning
        case .error: return .error
        }
    }
}
#endif

public extension EnvironmentValues {
    @Entry var haptics: HapticsService = HapticsService()
}
