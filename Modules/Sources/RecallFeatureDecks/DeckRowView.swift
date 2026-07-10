import SwiftUI
import RecallPersistence
import RecallDesignSystem

/// Строка колоды на главном экране: имя, «cards for today», мини-прогресс.
struct DeckRowView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @State private var stats: DeckStatistics = .empty

    var body: some View {
        HStack(spacing: DS.Spacing.m) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(deck.name)
                    .font(.dsCardTitle)
                    .foregroundStyle(Color.dsTextPrimary)
                    .lineLimit(1)

                Text("Cards for today: \(stats.todayTotal)")
                    .font(.dsCaption)
                    .foregroundStyle(stats.todayTotal > 0 ? Color.dsAccent : Color.dsTextSecondary)

                DeckProgressBar(notStudied: stats.notStudied, learning: stats.learning, mastered: stats.mastered)
                    .padding(.top, 2)
            }

            Spacer(minLength: DS.Spacing.s)

            if stats.todayTotal > 0 {
                Text("\(stats.todayTotal)")
                    .font(.dsStatNumber)
                    .foregroundStyle(Color.dsAccent)
                    .monospacedDigit()
            }
            Image(systemName: "chevron.right")
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(Color.dsTextTertiary)
        }
        .recallCard()
        .task(id: deck.updatedAt) {
            stats = SchedulingService(context: context).statistics(for: deck)
        }
    }
}
