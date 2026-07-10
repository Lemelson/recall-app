import SwiftUI

/// Шапка нижнего листа в стиле референса: центрированный заголовок и круглая
/// стеклянная кнопка закрытия справа, отделённая тонким сепаратором.
/// Используется в New deck, Import cards и других модалках для единообразия.
public struct SheetHandleHeader: View {
    let title: String
    var onClose: () -> Void

    public init(title: String, onClose: @escaping () -> Void) {
        self.title = title
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.dsTextPrimary)
                HStack {
                    Spacer()
                    // Метка «Close» скрыта визуально, но озвучивается VoiceOver.
                    Button(action: onClose) {
                        Label("Close", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.glass)
                    .tint(.dsTextSecondary)
                }
            }
            .padding(.horizontal, DS.Spacing.m)
            .padding(.top, DS.Spacing.m)
            .padding(.bottom, DS.Spacing.s)

            Divider().overlay(Color.dsSeparator)
        }
    }
}
