import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import RecallCore
import RecallPersistence
import RecallDesignSystem

/// Прогресс: стрик, активность (теплокарта), прогноз нагрузки, качество ответов
/// и разбивка по колодам. Всё считается локально из ReviewLog / ReviewState.
public struct StatsView: View {
    /// Окно теплокарты в неделях — столько истории нужно view на каждый рендер.
    static let heatmapWeeks = 16

    // Запрос ограничен окном теплокарты (оно шире остальных срезов: 30 дней
    // ответов, «сегодня»): view не сканирует всю историю на каждый body.
    @Query private var logs: [ReviewLog]
    @Query private var decks: [Deck]
    @Query(filter: #Predicate<ReviewState> { !$0.isSuspended })
    private var reviewStates: [ReviewState]
    @Environment(\.modelContext) private var context

    // Счётчики за всё время — отдельные агрегатные выборки (fetchCount /
    // только timestamp), обновляются по факту изменения окна, а не на рендер.
    @State private var allTimeReviews = 0
    @State private var currentStreak = 0
    @State private var longestStreak = 0

    public init() {
        let calendar = Calendar.current
        let cutoff = calendar.date(
            byAdding: .weekOfYear, value: -Self.heatmapWeeks, to: calendar.startOfDay(for: .now)
        ) ?? .distantPast
        _logs = Query(filter: #Predicate<ReviewLog> { $0.timestamp >= cutoff })
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                let digest = StatsDigest(logs: logs)
                VStack(spacing: DS.Spacing.l) {
                    if logs.isEmpty && allTimeReviews == 0 { firstRunNudge }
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
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    // Локальный бэкап истории (обещание из Terms): CSV собирается
                    // лениво в момент шаринга, не на каждый показ экрана.
                    ShareLink(
                        item: StudyHistoryCSVFile(container: context.container),
                        preview: SharePreview("Recall study history", icon: Image(systemName: "tablecells"))
                    ) {
                        Label("Export study history", systemImage: "square.and.arrow.up")
                    }
                    .disabled(allTimeReviews == 0)
                }
            }
            .task(id: logs.count) { refreshAllTime() }
        }
    }

    /// Всё-время-агрегаты: COUNT — через fetchCount, стрики — по одним лишь
    /// timestamp (стрик длиннее окна теплокарты не должен обрезаться, и цифра
    /// обязана совпадать с лидербордом, который тоже считает по всей истории).
    private func refreshAllTime() {
        allTimeReviews = (try? context.fetchCount(FetchDescriptor<ReviewLog>())) ?? logs.count
        var descriptor = FetchDescriptor<ReviewLog>()
        descriptor.propertiesToFetch = [\.timestamp]
        let calendar = Calendar.current
        let days = Set(((try? context.fetch(descriptor)) ?? []).map { calendar.startOfDay(for: $0.timestamp) })
        let streaks = StreakCalculator.streaks(activeDays: days, calendar: calendar)
        currentStreak = streaks.current
        longestStreak = streaks.longest
    }

    // MARK: Первый запуск

    private var firstRunNudge: some View {
        VStack(spacing: DS.Spacing.xs) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(.title, weight: .semibold))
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
            statTile(value: "\(currentStreak)", label: currentStreak == 1 ? "day streak" : "days streak",
                     systemImage: "flame.fill", color: .orange)
            statTile(value: "\(digest.reviewsToday)", label: "Reviews today",
                     systemImage: "rectangle.on.rectangle", color: .dsAccent)
            statTile(value: digest.studyMinutesTodayDisplay, label: "Minutes today",
                     systemImage: "clock.fill", color: .dsLearning)
        }
    }

    private func statTile(value: String, label: String, systemImage: String, color: Color) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            Image(systemName: systemImage)
                .font(.system(.callout, weight: .semibold))
                .foregroundStyle(color)
            // Плитка не может переливаться — крупные значения ужимаются.
            Text(value)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }

    // MARK: Активность

    private func activityCard(_ digest: StatsDigest) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Activity").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
                Spacer()
                if longestStreak > 0 {
                    Label("Best streak: \(longestStreak)", systemImage: "trophy.fill")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }
            }
            ActivityHeatmap(reviewsByDay: digest.reviewsByDay, weeks: Self.heatmapWeeks)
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
                Text("\(allTimeReviews) reviews all time")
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
                NavigationLink { DeckStatsDetailView(deck: deck) } label: {
                    deckRow(deck)
                }
                .buttonStyle(.plain)
            }
        }
        .recallCard(padding: DS.Spacing.m)
    }

    private func deckRow(_ deck: Deck) -> some View {
        let buckets = DeckBucketTally(cards: deck.cards)
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack {
                Text(deck.name).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary).lineLimit(1)
                Spacer()
                Text("\(deck.cards.count) cards").font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                Image(systemName: "chevron.right")
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(Color.dsTextTertiary)
            }
            DeckProgressBar(notStudied: buckets.notStudied, learning: buckets.learning, mastered: buckets.mastered)
        }
        .padding(.vertical, DS.Spacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(deck.name)
        .accessibilityValue("\(deck.cards.count) cards: \(buckets.mastered) mastered, \(buckets.learning) learning, \(buckets.notStudied) not studied")
    }
}

/// Покарточная разбивка колоды по корзинам. Состояние карточки — её основное
/// (forward) незамороженное направление, как в деталке колоды: пофактовый счёт
/// ReviewState завышал бы сегменты (reverse — второе состояние той же карточки),
/// и сумма не сходилась бы с числом карточек.
struct DeckBucketTally {
    var notStudied = 0
    var learning = 0
    var mastered = 0

    init(cards: [Card]) {
        for card in cards {
            let active = card.reviewStates.filter { !$0.isSuspended }
            // Всё заморожено → показываем прогресс по любому состоянию:
            // заморозка исключает из учёбы, но не стирает выученное.
            let pool = active.isEmpty ? card.reviewStates : active
            let state = pool.first { $0.direction == .forward }?.state
                ?? pool.first?.state ?? .notStudied
            switch state.bucket {
            case .notStudied: notStudied += 1
            case .learning:   learning += 1
            case .mastered:   mastered += 1
            }
        }
    }
}

/// Transferable-обёртка экспорта: файл создаётся лениво в момент передачи.
/// Держит Sendable-контейнер, а не контекст — выгрузка идёт в фоновом контексте.
struct StudyHistoryCSVFile: Transferable {
    let container: ModelContainer

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            SentTransferredFile(try file.writeCSV())
        }
    }

    private func writeCSV() throws -> URL {
        let csv = try ReviewLogCSV.export(context: ModelContext(container))
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Recall study history.csv")
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

#Preview {
    StatsView()
        .modelContainer(RecallModelContainer.preview())
}
