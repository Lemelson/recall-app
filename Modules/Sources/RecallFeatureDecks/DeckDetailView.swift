import SwiftUI
import SwiftData
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallFeatureStudy
import RecallFeatureCardEditor

/// Деталка колоды: статистика «на сегодня», запуск учёбы, список карточек, добавление.
public struct DeckDetailView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmingDelete = false

    @State private var stats: DeckStatistics = .empty
    @State private var statsVersion = 0

    @State private var sort: SortOption = .newest
    @State private var filter: FilterOption = .all

    @State private var studying = false
    @State private var sharing = false
    @State private var showingAddOptions = false
    @State private var addingManually = false
    @State private var importingBulk = false
    @State private var creatingWithAI = false
    @State private var showingSchedulerInfo = false
    @State private var editingCard: Card?
    @State private var movingCard: Card?
    @State private var deletingCard: Card?

    public init(deck: Deck) { self.deck = deck }

    enum SortOption: String, CaseIterable, Identifiable {
        case newest, oldest, state
        var id: String { rawValue }
        var title: String {
            switch self {
            case .newest: return "Newest"
            case .oldest: return "Oldest"
            case .state: return "By state"
            }
        }
    }

    enum FilterOption: String, CaseIterable, Identifiable {
        case all, notStudied, learning, mastered
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "All"
            case .notStudied: return "Not studied"
            case .learning: return "Learning"
            case .mastered: return "Mastered"
            }
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                header
                todayCard
                cardsSection
            }
            .padding(DS.Spacing.m)
            .padding(.bottom, 80)
        }
        .recallScreenBackground()
        .inlineNavTitle("")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    haptics.selection()
                    sharing = true
                } label: {
                    Label("Share deck", systemImage: "square.and.arrow.up")
                }
                .disabled(deck.cards.isEmpty)
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        renameText = deck.name
                        renaming = true
                    } label: { Label("Rename deck", systemImage: "pencil") }
                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: { Label("Delete deck", systemImage: "trash") }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
        }
        .alert("Rename deck", isPresented: $renaming) {
            TextField("Deck name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    try? DeckRepository(context: context).rename(deck, to: trimmed)
                    haptics.selection()
                }
            }
        }
        .confirmationDialog("Delete “\(deck.name)”?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete deck", role: .destructive) {
                try? DeckRepository(context: context).delete(deck)
                haptics.notify(.warning)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes the deck and its \(deck.cards.count) card\(deck.cards.count == 1 ? "" : "s"). This can't be undone.")
        }
        .safeAreaInset(edge: .bottom) { addButton }
        .task(id: statsVersion) { refreshStats() }
        .task(id: deck.updatedAt) { refreshStats() }
        .recallFullScreenCover(isPresented: $studying, onDismiss: bump) {
            StudyView(deck: deck)
        }
        .sheet(isPresented: $showingAddOptions) {
            AddCardsOptionsSheet(
                onAI: { creatingWithAI = true },
                onManual: { addingManually = true },
                onBulk: { importingBulk = true }
            )
        }
        .sheet(isPresented: $sharing) { ShareDeckSheet(deck: deck) }
        .sheet(isPresented: $addingManually, onDismiss: bump) { AddCardsView(deck: deck) }
        .sheet(isPresented: $importingBulk, onDismiss: bump) { ImportSourcePickerView(deck: deck) }
        .sheet(isPresented: $creatingWithAI, onDismiss: bump) { AICreateView(deck: deck) }
        .sheet(isPresented: $showingSchedulerInfo, onDismiss: bump) { LearningAlgorithmPickerView(deck: deck) }
        .sheet(item: $editingCard, onDismiss: bump) { EditCardView(card: $0) }
        .sheet(item: $movingCard, onDismiss: bump) { MoveCardSheet(card: $0) }
        .confirmationDialog(
            "Delete this card?",
            isPresented: Binding(get: { deletingCard != nil }, set: { if !$0 { deletingCard = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete card", role: .destructive) {
                if let card = deletingCard { delete(card) }
                deletingCard = nil
            }
            Button("Cancel", role: .cancel) { deletingCard = nil }
        } message: {
            Text("This removes the card and its progress. This can't be undone.")
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(deck.name)
                .font(.dsScreenTitle)
                .foregroundStyle(Color.dsTextPrimary)
            Button { showingSchedulerInfo = true } label: {
                HStack(spacing: 4) {
                    Text("Learning algorithm:").foregroundStyle(Color.dsTextSecondary)
                    Text(schedulerName).foregroundStyle(Color.dsAccent)
                    Image(systemName: "info.circle").foregroundStyle(Color.dsAccent)
                }
                .font(.dsCaption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var schedulerName: String {
        SchedulerRegistry.shared.scheduler(for: deck.schedulerType)?.displayName ?? "Spaced repetition"
    }

    // MARK: Today card

    private var todayCard: some View {
        VStack(spacing: DS.Spacing.l) {
            VStack(spacing: 2) {
                Text("\(stats.todayTotal)")
                    .font(.dsBigNumber)
                    .foregroundStyle(Color.dsTextPrimary)
                    .contentTransition(.numericText())
                Text("cards for today")
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextSecondary)
            }

            HStack(spacing: 0) {
                StatColumn(value: stats.todayNew, title: "Not studied", systemImage: "plus.square.dashed", color: .dsNotStudied)
                divider
                StatColumn(value: stats.todayLearning, title: "Learning", systemImage: "clock", color: .dsLearning)
                divider
                StatColumn(value: stats.todayReview, title: "To review", systemImage: "graduationcap", color: .dsMastered)
            }

            PrimaryActionButton("Study cards", systemImage: "play.fill") {
                haptics.impact(.medium)
                studying = true
            }
            .disabled(stats.todayTotal == 0)
            .opacity(stats.todayTotal == 0 ? 0.5 : 1)
        }
        .recallCard(padding: DS.Spacing.l)
    }

    private var divider: some View {
        Rectangle().fill(Color.dsSeparator).frame(width: 1, height: 36)
    }

    // MARK: Cards section

    private var cardsSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            SectionHeader("Cards in deck (\(deck.cards.count))")

            DeckProgressBar(notStudied: stats.notStudied, learning: stats.learning, mastered: stats.mastered)
            HStack(spacing: DS.Spacing.m) {
                StateLegendItem(color: .dsNotStudied, count: stats.notStudied, title: "Not studied")
                StateLegendItem(color: .dsLearning, count: stats.learning, title: "Learning")
                StateLegendItem(color: .dsMastered, count: stats.mastered, title: "Mastered")
            }

            controlsRow

            if displayedCards.isEmpty {
                Text(deck.cards.isEmpty
                     ? "No cards yet. Tap “Add cards” to get started."
                     : "No \(filter.title.lowercased()) cards. Try a different filter.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, DS.Spacing.xl)
            } else {
                LazyVStack(spacing: DS.Spacing.xs) {
                    ForEach(displayedCards) { card in
                        CardListRow(
                            card: card,
                            onEdit: { editingCard = card },
                            onMove: { movingCard = card },
                            onFreeze: { toggleFreeze(card) },
                            onReset: { resetProgress(card) },
                            onDelete: { deletingCard = card }
                        )
                    }
                }
            }
        }
    }

    private var controlsRow: some View {
        HStack {
            Menu {
                Picker("Sort", selection: $sort) {
                    ForEach(SortOption.allCases) { Text($0.title).tag($0) }
                }
            } label: {
                Label(sort.title, systemImage: "arrow.up.arrow.down").font(.dsCaption)
                    .padding(.horizontal, DS.Spacing.s).padding(.vertical, 6)
                    .background(Color.dsSurfaceElevated, in: Capsule())
            }
            Spacer()
            Menu {
                Picker("Filter", selection: $filter) {
                    ForEach(FilterOption.allCases) { Text($0.title).tag($0) }
                }
            } label: {
                Label(filter == .all ? "Filters" : filter.title, systemImage: "line.3.horizontal.decrease")
                    .font(.dsCaption)
                    .padding(.horizontal, DS.Spacing.s).padding(.vertical, 6)
                    .background(Color.dsSurfaceElevated, in: Capsule())
            }
        }
        .foregroundStyle(Color.dsTextPrimary)
        .tint(.dsAccent)
    }

    private var addButton: some View {
        FloatingGlassButton("Add cards", systemImage: "plus") {
            showingAddOptions = true
        }
        .padding(.bottom, DS.Spacing.xs)
    }

    // MARK: Data

    private var displayedCards: [Card] {
        var cards = deck.cards
        switch filter {
        case .all: break
        case .notStudied: cards = cards.filter { primaryBucket($0) == .notStudied }
        case .learning: cards = cards.filter { primaryBucket($0) == .learning }
        case .mastered: cards = cards.filter { primaryBucket($0) == .mastered }
        }
        switch sort {
        case .newest: cards.sort { $0.createdAt > $1.createdAt }
        case .oldest: cards.sort { $0.createdAt < $1.createdAt }
        case .state:  cards.sort { primaryState($0).rawValue < primaryState($1).rawValue }
        }
        return cards
    }

    private func primaryState(_ card: Card) -> CardLearningState {
        card.reviewStates.first { $0.direction == .forward }?.state
            ?? card.reviewStates.first?.state ?? .notStudied
    }

    private func primaryBucket(_ card: Card) -> CardLearningState.Bucket { primaryState(card).bucket }

    private func refreshStats() {
        stats = SchedulingService(context: context).statistics(for: deck)
    }

    private func bump() { statsVersion += 1 }

    private func toggleFreeze(_ card: Card) {
        try? CardRepository(context: context).setFrozen(card, !card.isFrozen)
        haptics.selection(); bump()
    }

    private func resetProgress(_ card: Card) {
        try? CardRepository(context: context).resetProgress(card); bump()
    }

    private func delete(_ card: Card) {
        try? CardRepository(context: context).delete(card)
        haptics.notify(.warning); bump()
    }
}
