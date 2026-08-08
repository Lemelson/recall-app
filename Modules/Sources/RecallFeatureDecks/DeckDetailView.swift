import SwiftUI
import SwiftData
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing
import RecallSocial
import RecallFeatureStudy
import RecallFeatureCardEditor

/// Деталка колоды: статистика «на сегодня», запуск учёбы, список карточек, добавление.
public struct DeckDetailView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialBackend) private var social
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Query private var settingsRows: [UserSettings]

    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmingDelete = false
    @State private var showingPublishGate = false
    @State private var publishMessage: String?
    @State private var showingPublishResult = false
    @State private var mutationError: String?

    @State private var stats: DeckStatistics = .empty
    @State private var statsVersion = 0

    @State private var sort: SortOption = .newest
    @State private var filter: FilterOption = .all
    @State private var selectedTag: String?
    @State private var search = ""

    @State private var studying = false
    @State private var sharing = false
    @State private var showingOptions = false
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
                        showingOptions = true
                    } label: { Label("Deck options", systemImage: "slider.horizontal.3") }
                    Button {
                        renameText = deck.name
                        renaming = true
                    } label: { Label("Rename deck", systemImage: "pencil") }
                    if !deck.cards.isEmpty {
                        Button {
                            publishTapped()
                        } label: {
                            Label(deck.isPublished ? "Unpublish" : "Publish to library",
                                  systemImage: deck.isPublished ? "square.and.arrow.up.fill" : "square.and.arrow.up")
                        }
                    }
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
                    do {
                        try DeckRepository(context: context).rename(deck, to: trimmed)
                        haptics.selection()
                    } catch {
                        mutationError = "The deck was not renamed. \(error.localizedDescription)"
                        haptics.notify(.error)
                    }
                }
            }
        }
        .alert("Publishing", isPresented: $showingPublishResult) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(publishMessage ?? "")
        }
        .alert("Couldn’t save the change", isPresented: mutationErrorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(mutationError ?? "Please try again.")
        }
        // Гейт публикации — как в списке колод: объясняем и предлагаем включить.
        .alert("Publishing is turned off", isPresented: $showingPublishGate) {
            Button("Turn on & publish") {
                // Fetch-or-insert: на свежей установке (Settings ещё не
                // открывали) строки нет, и `first?` терял бы флаг молча.
                UserSettings.ensure(in: context).allowPublishing = true
                do {
                    try context.save()
                    publish()
                } catch {
                    context.rollback()
                    mutationError = "Publishing is still off because the setting could not be saved. \(error.localizedDescription)"
                    haptics.notify(.error)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                social.isRemote
                    ? "“Allow publishing my decks” is off in Settings → Community. Turning it on lets you upload this deck and profile attribution to the community catalog."
                    : "“Allow publishing my decks” is off in Settings → Community. In this build, published decks stay in your Library on this device."
            )
        }
        .confirmationDialog("Delete “\(deck.name)”?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete deck", role: .destructive) {
                deleteDeck()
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
        .sheet(isPresented: $showingOptions, onDismiss: bump) { DeckOptionsSheet(deck: deck) }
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
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("Learning algorithm:")
                            .foregroundStyle(Color.dsTextSecondary)
                        Label(schedulerName, systemImage: "info.circle")
                            .foregroundStyle(Color.dsAccent)
                    }
                    .font(.dsCaption)
                    .multilineTextAlignment(.leading)
                } else {
                    HStack(spacing: 4) {
                        Text("Learning algorithm:").foregroundStyle(Color.dsTextSecondary)
                        Text(schedulerName).foregroundStyle(Color.dsAccent)
                        Image(systemName: "info.circle").foregroundStyle(Color.dsAccent)
                    }
                    .font(.dsCaption)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Имя алгоритма — из каталога пресетов (единый источник с обоими пикерами).
    private var schedulerName: String {
        LearningAlgorithmCatalog.preset(for: deck.schedulerType)?.title
            ?? SchedulerRegistry.shared.scheduler(for: deck.schedulerType)?.displayName
            ?? "Spaced repetition"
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

            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: DS.Spacing.s) {
                    StatColumn(value: stats.todayNew, title: "Not studied", systemImage: "plus.square.dashed", color: .dsNotStudied)
                    StatColumn(value: stats.todayLearning, title: "Learning", systemImage: "clock", color: .dsLearning)
                    StatColumn(value: stats.todayReview, title: "To review", systemImage: "graduationcap", color: .dsMastered)
                }
            } else {
                HStack(spacing: 0) {
                    StatColumn(value: stats.todayNew, title: "Not studied", systemImage: "plus.square.dashed", color: .dsNotStudied)
                    divider
                    StatColumn(value: stats.todayLearning, title: "Learning", systemImage: "clock", color: .dsLearning)
                    divider
                    StatColumn(value: stats.todayReview, title: "To review", systemImage: "graduationcap", color: .dsMastered)
                }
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
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    StateLegendItem(color: .dsNotStudied, count: stats.notStudied, title: "Not studied")
                    StateLegendItem(color: .dsLearning, count: stats.learning, title: "Learning")
                    StateLegendItem(color: .dsMastered, count: stats.mastered, title: "Mastered")
                }
            } else {
                HStack(spacing: DS.Spacing.m) {
                    StateLegendItem(color: .dsNotStudied, count: stats.notStudied, title: "Not studied")
                    StateLegendItem(color: .dsLearning, count: stats.learning, title: "Learning")
                    StateLegendItem(color: .dsMastered, count: stats.mastered, title: "Mastered")
                }
            }

            searchField
            controlsRow

            if displayedCards.isEmpty {
                Text(emptyCardsMessage)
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

    /// Поле поиска по карточкам (стиль совпадает с поиском в библиотеке).
    private var searchField: some View {
        HStack(spacing: DS.Spacing.s) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.dsTextSecondary)
            TextField("Search cards", text: $search)
                .font(.dsBody)
                .foregroundStyle(Color.dsTextPrimary)
                .autocorrectionDisabled()
            if isSearching {
                Button { search = "" } label: {
                    Label("Clear search", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Color.dsTextTertiary)
                }
            }
        }
        .padding(.horizontal, DS.Spacing.m)
        .padding(.vertical, DS.Spacing.s)
        .background(Color.dsSurfaceElevated, in: Capsule())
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
                if !allTags.isEmpty {
                    Picker("Tag", selection: $selectedTag) {
                        Text("Any tag").tag(String?.none)
                        ForEach(allTags, id: \.self) { tag in
                            Label(tag, systemImage: "tag").tag(String?.some(tag))
                        }
                    }
                }
            } label: {
                Label(filterLabel, systemImage: "line.3.horizontal.decrease")
                    .font(.dsCaption)
                    .padding(.horizontal, DS.Spacing.s).padding(.vertical, 6)
                    .background(Color.dsSurfaceElevated, in: Capsule())
            }
        }
        .foregroundStyle(Color.dsTextPrimary)
        .tint(.dsAccent)
    }

    private var filterLabel: String {
        switch (filter, selectedTag) {
        case (.all, nil): return "Filters"
        case (.all, let tag?): return tag
        case (let filter, nil): return filter.title
        case (let filter, let tag?): return "\(filter.title) · \(tag)"
        }
    }

    private var addButton: some View {
        FloatingGlassButton("Add cards", systemImage: "plus") {
            showingAddOptions = true
        }
        .padding(.bottom, DS.Spacing.xs)
    }

    // MARK: Data

    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Все теги колоды (для меню фильтра), отсортированы без учёта регистра.
    private var allTags: [String] {
        Array(Set(deck.cards.flatMap(\.tags)))
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private var emptyCardsMessage: String {
        if deck.cards.isEmpty { return "No cards yet. Tap “Add cards” to get started." }
        if isSearching { return "No cards match “\(search)”." }
        if let selectedTag { return "No cards tagged “\(selectedTag)” here. Try a different filter." }
        return "No \(filter.title.lowercased()) cards. Try a different filter."
    }

    private var displayedCards: [Card] {
        var cards = deck.cards
        switch filter {
        case .all: break
        case .notStudied: cards = cards.filter { primaryBucket($0) == .notStudied }
        case .learning: cards = cards.filter { primaryBucket($0) == .learning }
        case .mastered: cards = cards.filter { primaryBucket($0) == .mastered }
        }
        if let selectedTag {
            cards = cards.filter { $0.tags.contains(selectedTag) }
        }
        if isSearching {
            let query = search.trimmingCharacters(in: .whitespaces)
            cards = cards.filter { card in
                card.frontPreview.localizedCaseInsensitiveContains(query)
                    || card.backPreview.localizedCaseInsensitiveContains(query)
                    || card.tags.contains { $0.localizedCaseInsensitiveContains(query) }
            }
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
        do {
            try CardRepository(context: context).setFrozen(card, !card.isFrozen)
            haptics.selection()
            bump()
        } catch {
            mutationError = "The card’s frozen state was not changed. \(error.localizedDescription)"
            haptics.notify(.error)
        }
    }

    private func resetProgress(_ card: Card) {
        do {
            try CardRepository(context: context).resetProgress(card)
            haptics.selection()
            bump()
        } catch {
            mutationError = "The card’s progress was not reset. \(error.localizedDescription)"
            haptics.notify(.error)
        }
    }

    private func delete(_ card: Card) {
        do {
            try CardRepository(context: context).delete(card)
            haptics.notify(.warning)
            bump()
        } catch {
            mutationError = "The card was not deleted. \(error.localizedDescription)"
            haptics.notify(.error)
        }
    }

    private var mutationErrorPresented: Binding<Bool> {
        Binding(get: { mutationError != nil }, set: { if !$0 { mutationError = nil } })
    }

    private func deleteDeck() {
        Task {
            do {
                if deck.isPublished {
                    try await publishingService.unpublish(deck)
                }
                try DeckRepository(context: context).delete(deck)
                haptics.notify(.warning)
                dismiss()
            } catch {
                mutationError = "The deck was not deleted. \(error.localizedDescription)"
                haptics.notify(.error)
            }
        }
    }

    // MARK: Публикация

    private func publishTapped() {
        if deck.isPublished {
            unpublish()
        } else if settingsRows.first?.allowPublishing == true {
            publish()
        } else {
            showingPublishGate = true
        }
    }

    private var publishingService: DeckPublishingService {
        DeckPublishingService(context: context, social: social, sharing: SharingConfiguration.shared.defaultBackend)
    }

    private func publish() {
        Task {
            do {
                let outcome = try await publishingService.publish(deck)
                var message = "“\(deck.name)” is now in Library → Your published decks."
                if let code = outcome.shareCode {
                    message += " Deck code: \(code)."
                }
                if outcome.isLocalOnly {
                    message += " Stored only in your Library on this device."
                }
                publishMessage = message
                haptics.notify(.success)
            } catch {
                publishMessage = error.localizedDescription
                haptics.notify(.error)
            }
            showingPublishResult = true
        }
    }

    private func unpublish() {
        Task {
            do {
                try await publishingService.unpublish(deck)
                haptics.selection()
            } catch {
                publishMessage = error.localizedDescription
                haptics.notify(.error)
                showingPublishResult = true
            }
        }
    }
}

#Preview {
    // Колода из демо-контейнера: превью деталки с реальным прогрессом.
    let container = RecallModelContainer.preview()
    let deck = (try? container.mainContext.fetch(FetchDescriptor<Deck>()))?
        .first { !$0.cards.isEmpty } ?? Deck(name: "Preview deck")
    NavigationStack { DeckDetailView(deck: deck) }
        .modelContainer(container)
}
