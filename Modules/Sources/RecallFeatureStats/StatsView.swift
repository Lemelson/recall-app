import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem

/// Статистика и прогресс (фаза 2). Базовые показатели считаются из ReviewLog уже сейчас;
/// heatmap/forecast добавляются поверх.
public struct StatsView: View {
    @Query private var logs: [ReviewLog]
    @Query private var decks: [Deck]

    public init() {}

    private var reviewsToday: Int {
        let start = Calendar.current.startOfDay(for: .now)
        return logs.filter { $0.timestamp >= start }.count
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.l) {
                    HStack(spacing: DS.Spacing.m) {
                        statTile(value: "\(reviewsToday)", label: "Reviews today", color: .dsAccent)
                        statTile(value: "\(logs.count)", label: "Total reviews", color: .dsLearning)
                        statTile(value: "\(decks.count)", label: "Decks", color: .dsMastered)
                    }

                    ContentUnavailableView {
                        Label("Detailed stats", systemImage: "chart.bar.xaxis")
                    } description: {
                        Text("Streaks, activity heatmap and load forecast are coming. Every review is already logged for this.")
                    }
                    .padding(.top, DS.Spacing.xl)
                }
                .padding(DS.Spacing.m)
            }
            .recallScreenBackground()
            .largeNavTitle("Progress")
        }
    }

    private func statTile(value: String, label: String, color: Color) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            Text(value)
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.5).lineLimit(1)
                .foregroundStyle(color)
            Text(label)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)   // резервируем 2 строки → все плитки одной высоты
        }
        .frame(maxWidth: .infinity)
        .recallCard(padding: DS.Spacing.m)
    }
}
