import SwiftUI
import RecallDesignSystem

/// Нижний лист действий над карточкой в сессии (Edit / Move / Freeze / Reset) —
/// крупные строки с иконками, как в референсе. Заменяет выпадающее меню.
struct CardActionsSheet: View {
    let isFrozen: Bool
    var onEdit: () -> Void
    var onMove: () -> Void
    var onToggleFreeze: () -> Void
    var onReset: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            row("Edit card", systemImage: "pencil") { dismiss(); onEdit() }
            row("Move card", systemImage: "arrow.turn.up.right") { dismiss(); onMove() }
            row(isFrozen ? "Unfreeze card" : "Freeze card", systemImage: isFrozen ? "play.fill" : "pause.fill") {
                dismiss(); onToggleFreeze()
            }
            row("Reset progress", systemImage: "arrow.counterclockwise", tint: .red) { dismiss(); onReset() }
        }
        .padding(DS.Spacing.m)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(340)])
        .presentationBackground(.thinMaterial)
        .presentationDragIndicator(.visible)
    }

    private func row(_ title: String, systemImage: String, tint: Color = .dsTextPrimary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 28)
                    .foregroundStyle(tint)
                Text(title).font(.dsCardTitle).foregroundStyle(tint)
                Spacer()
            }
            .padding(.vertical, DS.Spacing.m)
            .padding(.horizontal, DS.Spacing.m)
            .frame(maxWidth: .infinity)
            .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
