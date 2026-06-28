import SwiftUI
import RecallPersistence
import RecallDesignSystem

/// Нижний лист выбора способа добавления карточек (как в референсе).
struct AddCardsOptionsSheet: View {
    var onAI: () -> Void
    var onManual: () -> Void
    var onBulk: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: DS.Spacing.s) {
            aiRow { dismiss(); onAI() }
            optionRow(
                title: "Add manually", subtitle: "Create flashcards one by one",
                systemImage: "rectangle.stack"
            ) { dismiss(); onManual() }
            optionRow(
                title: "Import in bulk", subtitle: "Import from CSV, Quizlet, Anki, PDF",
                systemImage: "square.and.arrow.down"
            ) { dismiss(); onBulk() }
        }
        .padding(DS.Spacing.m)
        .presentationDetents([.height(300)])
        .presentationBackground(.thinMaterial)
    }

    /// Яркая «ИИ»-опция — сразу видно, что генерирует искусственный интеллект.
    private func aiRow(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: "sparkles")
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 32)
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Create with AI").font(.dsCardTitle).foregroundStyle(.white)
                    Text("Generate cards from a topic or text").font(.dsCaption).foregroundStyle(.white.opacity(0.85))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.85))
            }
            .padding(DS.Spacing.m)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.55, green: 0.30, blue: 0.95),
                             Color(red: 0.85, green: 0.25, blue: 0.60),
                             Color(red: 0.98, green: 0.55, blue: 0.25)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
            )
        }
        .buttonStyle(.plain)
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
