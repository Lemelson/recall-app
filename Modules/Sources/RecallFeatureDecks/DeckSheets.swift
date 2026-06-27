import SwiftUI
import RecallPersistence
import RecallDesignSystem

/// Нижний лист выбора способа добавления карточек (как в референсе).
struct AddCardsOptionsSheet: View {
    var onManual: () -> Void
    var onBulk: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            optionRow(
                title: "Add manually", subtitle: "Create flashcards one by one",
                systemImage: "rectangle.stack"
            ) { dismiss(); onManual() }
            optionRow(
                title: "Import in bulk", subtitle: "Import from Anki, Quizlet or CSV",
                systemImage: "square.and.arrow.down"
            ) { dismiss(); onBulk() }
        }
        .padding(DS.Spacing.m)
        .presentationDetents([.height(220)])
        .presentationBackground(.thinMaterial)
    }

    private func optionRow(title: String, subtitle: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: systemImage)
                    .font(.system(size: 22))
                    .frame(width: 32)
                    .foregroundStyle(Color.dsTextPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                    Text(subtitle).font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Color.dsTextTertiary)
            }
            .recallCard(fill: .dsSurfaceElevated)
        }
        .buttonStyle(.plain)
    }
}
