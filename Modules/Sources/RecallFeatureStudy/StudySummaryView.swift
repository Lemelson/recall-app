import SwiftUI
import RecallDesignSystem

/// Экран итогов сессии.
struct StudySummaryView: View {
    let model: StudySessionModel
    var onDone: () -> Void

    private var minutes: Int { max(1, Int(model.elapsed / 60)) }

    var body: some View {
        VStack(spacing: DS.Spacing.xl) {
            Spacer()

            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.dsLearning)
                .symbolEffect(.bounce, value: model.finished)

            VStack(spacing: DS.Spacing.xs) {
                Text("Session complete")
                    .font(.dsScreenTitle)
                    .foregroundStyle(Color.dsTextPrimary)
                Text(model.deckName)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)
            }

            HStack(spacing: DS.Spacing.m) {
                summaryStat(value: "\(model.reviewedCount)", label: "Reviewed", color: .dsAccent)
                summaryStat(value: "\(model.learnedCount)", label: "Learned", color: .dsLearning)
                summaryStat(value: "\(minutes)m", label: "Time", color: .dsMastered)
            }
            .padding(.horizontal, DS.Spacing.m)

            Spacer()

            VStack(spacing: DS.Spacing.m) {
                // Возврат в сессию: undo снимает finished, StudyView показывает последнюю карточку.
                if model.canUndo {
                    Button {
                        withAnimation(DS.Motion.snappy) { model.undo() }
                    } label: {
                        Label("Undo last answer", systemImage: "arrow.uturn.backward")
                            .font(.system(.subheadline, weight: .semibold))
                            .padding(.vertical, DS.Spacing.s)
                            .padding(.horizontal, DS.Spacing.m)
                    }
                    .buttonStyle(.glass)
                    .tint(.dsTextSecondary)
                }

                PrimaryActionButton("Done", systemImage: "checkmark") { onDone() }
            }
            .padding(.horizontal, DS.Spacing.m)
            .padding(.bottom, DS.Spacing.l)
        }
    }

    private func summaryStat(value: String, label: String, color: Color) -> some View {
        VStack(spacing: DS.Spacing.xxs) {
            Text(value)
                .font(.dsStatNumber)
                .foregroundStyle(color)
            Text(label)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
    }
}
