import SwiftUI
import SwiftData
import RecallCore
import RecallPersistence
import RecallDesignSystem

/// Статистика одной колоды: активность, прогноз, качество ответов, состав.
/// Тот же StatsDigest, что и на общем экране, но поверх логов конкретной колоды.
/// Стрики здесь не показываем: стрик — свойство привычки заниматься, не колоды.
struct DeckStatsDetailView: View {
    let deck: Deck

    // Логи ограничены окном теплокарты (см. StatsView) и колодой.
    @Query private var logs: [ReviewLog]
    @Query private var reviewStates: [ReviewState]
    @Environment(\.modelContext) private var context

    /// Повторений за всё время — отдельный fetchCount, не скан логов.
    @State private var allTimeReviews = 0

    init(deck: Deck) {
        self.deck = deck
        let deckID = deck.id
        let calendar = Calendar.current
        let cutoff = calendar.date(
            byAdding: .weekOfYear, value: -StatsView.heatmapWeeks, to: calendar.startOfDay(for: .now)
        ) ?? .distantPast
        _logs = Query(filter: #Predicate<ReviewLog> { $0.deckID == deckID && $0.timestamp >= cutoff })
        _reviewStates = Query(filter: #Predicate<ReviewState> { $0.deckID == deckID && !$0.isSuspended })
    }

    var body: some View {
        ScrollView {
            let digest = StatsDigest(logs: logs)
            VStack(spacing: DS.Spacing.l) {
                compositionCard
                activityCard(digest)
                forecastCard
                answersCard(digest)
            }
            .padding(DS.Spacing.m)
            .padding(.bottom, DS.Spacing.xl)
        }
        .recallScreenBackground()
        .inlineNavTitle(deck.name)
        .task(id: logs.count) { refreshAllTime() }
    }

    private func refreshAllTime() {
        let deckID = deck.id
        let descriptor = FetchDescriptor<ReviewLog>(predicate: #Predicate { $0.deckID == deckID })
        allTimeReviews = (try? context.fetchCount(descriptor)) ?? logs.count
    }

    // MARK: Состав колоды

    private var compositionCard: some View {
        let buckets = DeckBucketTally(cards: deck.cards)
        return VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Cards").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
                Spacer()
                Text("\(deck.cards.count) total").font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            DeckProgressBar(notStudied: buckets.notStudied, learning: buckets.learning, mastered: buckets.mastered)
            HStack(spacing: DS.Spacing.m) {
                StateLegendItem(color: .dsNotStudied, count: buckets.notStudied, title: "Not studied")
                StateLegendItem(color: .dsLearning, count: buckets.learning, title: "Learning")
                StateLegendItem(color: .dsMastered, count: buckets.mastered, title: "Mastered")
            }
        }
        .recallCard(padding: DS.Spacing.m)
    }

    // MARK: Активность

    private func activityCard(_ digest: StatsDigest) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            Text("Activity").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            if logs.isEmpty {
                Text("No reviews in this deck yet — study it and the heatmap will fill in.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
            } else {
                ActivityHeatmap(reviewsByDay: digest.reviewsByDay, weeks: StatsView.heatmapWeeks)
            }
        }
        .recallCard(padding: DS.Spacing.m)
    }

    // MARK: Прогноз

    private var forecastCard: some View {
        // Прогноз — только начатые карточки; notStudied вводит дневной лимит.
        let dueDates = reviewStates
            .filter { $0.state == .learning || $0.state == .review || $0.state == .mastered }
            .map(\.dueDate)
        let buckets = StatsDigest.forecast(dueDates: dueDates, days: 7)
        return VStack(alignment: .leading, spacing: DS.Spacing.m) {
            Text("Upcoming reviews").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            if deck.isArchived {
                Text("This deck is archived — it isn't scheduled for study.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
            } else if buckets.allSatisfy({ $0 == 0 }) {
                Text("Nothing scheduled yet — study this deck and the forecast will fill in.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
            } else {
                ForecastBars(buckets: buckets)
            }
        }
        .recallCard(padding: DS.Spacing.m)
    }

    // MARK: Ответы

    private func answersCard(_ digest: StatsDigest) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Answers · 30 days").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
                Spacer()
                if let retention = digest.retention {
                    Text("\(Int((retention * 100).rounded()))% recalled")
                        .font(.dsCaption).foregroundStyle(Color.dsLearning)
                }
            }
            if digest.recentTotal == 0 {
                Text("No reviews in the last 30 days.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
            } else {
                RatingBreakdownBar(
                    again: digest.recentByRating[.again] ?? 0,
                    hard: digest.recentByRating[.hard] ?? 0,
                    good: digest.recentByRating[.good] ?? 0,
                    easy: digest.recentByRating[.easy] ?? 0
                )
                Text("\(allTimeReviews) reviews all time in this deck")
                    .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            }
        }
        .recallCard(padding: DS.Spacing.m)
    }
}

#Preview {
    let container = RecallModelContainer.preview()
    let deck = (try? container.mainContext.fetch(FetchDescriptor<Deck>()))?
        .first { !$0.cards.isEmpty } ?? Deck(name: "Preview deck")
    NavigationStack { DeckStatsDetailView(deck: deck) }
        .modelContainer(container)
}
