import SwiftUI
import SwiftData
import RecallCore
import RecallPersistence
import RecallDesignSystem

/// Прогресс: стрик, активность (теплокарта), прогноз нагрузки, качество ответов
/// и разбивка по колодам. Всё считается локально из ReviewLog / ReviewState.
public struct StatsView: View {
    @Query private var logs: [ReviewLog]
    @Query private var decks: [Deck]
    @Query(filter: #Predicate<ReviewState> { !$0.isSuspended })
    private var reviewStates: [ReviewState]

    public init() {}

    public var body: some View {
        NavigationStack {
            ScrollView {
                let digest = StatsDigest(logs: logs)
                VStack(spacing: DS.Spacing.l) {
                    if logs.isEmpty { firstRunNudge }
                    tilesRow(digest)
                    activityCard(digest)
                    forecastCard
                    answersCard(digest)
                    if !activeDecks.isEmpty { decksCard }
                }
                .padding(DS.Spacing.m)
                .padding(.bottom, DS.Spacing.xl)
            }
            .recallScreenBackground()
            .largeNavTitle("Progress")
        }
    }

    // MARK: Первый запуск

    private var firstRunNudge: some View {
        VStack(spacing: DS.Spacing.xs) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Color.dsAccent)
            Text("Your progress starts here")
                .font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            Text("Study a deck and your streak, activity and recall stats will appear on this screen.")
                .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .recallCard(padding: DS.Spacing.l)
    }

    // MARK: Плитки

    private func tilesRow(_ digest: StatsDigest) -> some View {
        HStack(spacing: DS.Spacing.m) {
            statTile(value: "\(digest.currentStreak)", label: digest.currentStreak == 1 ? "day streak" : "days streak",
                     systemImage: "flame.fill", color: .orange)
            statTile(value: "\(digest.reviewsToday)", label: "Reviews today",
                     systemImage: "rectangle.on.rectangle", color: .dsAccent)
            statTile(value: "\(digest.studyMinutesToday)", label: "Minutes today",
                     systemImage: "clock.fill", color: .dsLearning)
        }
    }

    private func statTile(value: String, label: String, systemImage: String, color: Color) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
            Text(value)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.5).lineLimit(1)
                .foregroundStyle(Color.dsTextPrimary)
                .contentTransition(.numericText())
            Text(label)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
        }
        .frame(maxWidth: .infinity)
        .recallCard(padding: DS.Spacing.m)
    }

    // MARK: Активность

    private func activityCard(_ digest: StatsDigest) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Activity").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
                Spacer()
                if digest.longestStreak > 0 {
                    Label("Best streak: \(digest.longestStreak)", systemImage: "trophy.fill")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }
            }
            ActivityHeatmap(reviewsByDay: digest.reviewsByDay)
        }
        .recallCard(padding: DS.Spacing.m)
    }

    // MARK: Прогноз

    private var forecastCard: some View {
        let buckets = StatsDigest.forecast(dueDates: upcomingDueDates, days: 7)
        return VStack(alignment: .leading, spacing: DS.Spacing.m) {
            Text("Upcoming reviews").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            if buckets.allSatisfy({ $0 == 0 }) {
                Text("Nothing scheduled yet — study a deck and the forecast will fill in.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
            } else {
                ForecastBars(buckets: buckets)
            }
        }
        .recallCard(padding: DS.Spacing.m)
    }

    /// dueDate уже начатых карточек (notStudied не в прогнозе — их разбирает дневной
    /// лимит). Архивные колоды не учатся, поэтому их состояния в прогноз не попадают;
    /// фильтр по денормализованному deckID — у ReviewState нет прямой связи с колодой.
    private var upcomingDueDates: [Date] {
        let archivedIDs = archivedDeckIDs
        return reviewStates
            .filter { !archivedIDs.contains($0.deckID) }
            .filter { $0.state == .learning || $0.state == .review || $0.state == .mastered }
            .map(\.dueDate)
    }

    private var archivedDeckIDs: Set<UUID> {
        Set(decks.filter(\.isArchived).map(\.id))
    }

    /// Активные (неархивные) колоды — для разбивки по колодам.
    private var activeDecks: [Deck] {
        decks.filter { !$0.isArchived }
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
                Text("\(logs.count) reviews all time")
                    .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            }
        }
        .recallCard(padding: DS.Spacing.m)
    }

    // MARK: Колоды

    private var decksCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            Text("Decks").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            ForEach(activeDecks) { deck in
                deckRow(deck)
            }
        }
        .recallCard(padding: DS.Spacing.m)
    }

    private func deckRow(_ deck: Deck) -> some View {
        let states = deck.cards.flatMap(\.reviewStates)
        let mastered = states.count(where: { $0.state == .mastered })
        let learning = states.count(where: { $0.state == .learning || $0.state == .review })
        let fresh = states.count(where: { $0.state == .notStudied })
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack {
                Text(deck.name).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary).lineLimit(1)
                Spacer()
                Text("\(deck.cards.count) cards").font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            DeckProgressBar(notStudied: fresh, learning: learning, mastered: mastered)
        }
        .padding(.vertical, DS.Spacing.xxs)
    }
}
