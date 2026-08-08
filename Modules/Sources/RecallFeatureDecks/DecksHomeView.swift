import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing
import RecallSocial

/// Главный экран: список колод со счётчиком «на сегодня», поиском и созданием новой.
/// Архивные колоды скрыты из основного списка и живут в свёрнутой секции внизу.
public struct DecksHomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.socialBackend) private var social
    @Query(filter: #Predicate<Deck> { !$0.isArchived }, sort: \Deck.createdAt, order: .reverse)
    private var decks: [Deck]
    @Query(filter: #Predicate<Deck> { $0.isArchived }, sort: \Deck.createdAt, order: .reverse)
    private var archivedDecks: [Deck]
    @Query private var settingsRows: [UserSettings]
    @State private var showingNewDeck = false
    @State private var sharingDeck: Deck?
    @State private var deletingDeck: Deck?
    @State private var renamingDeck: Deck?
    @State private var renameText = ""
    @State private var search = ""
    @State private var showingArchived = false
    @State private var duplicateMessage: String?
    @State private var showingDuplicateResult = false
    @State private var publishGateDeck: Deck?
    @State private var publishMessage: String?
    @State private var showingPublishResult = false
    @State private var mutationError: String?

    public init() {}

    private var allowPublishing: Bool { settingsRows.first?.allowPublishing ?? false }

    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    private var displayedDecks: [Deck] { filtered(decks) }
    private var displayedArchived: [Deck] { filtered(archivedDecks) }

    private func filtered(_ decks: [Deck]) -> [Deck] {
        guard isSearching else { return decks }
        let query = search.trimmingCharacters(in: .whitespaces)
        return decks.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    public var body: some View {
        NavigationStack {
            Group {
                if decks.isEmpty && archivedDecks.isEmpty {
                    emptyState
                } else {
                    deckList
                }
            }
            .recallScreenBackground()
            .largeNavTitle("Decks")
            .searchable(text: $search, prompt: "Search decks")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    // Текст в тулбаре скрыт системой, но озвучивается VoiceOver.
                    Button("New deck", systemImage: "plus") { showingNewDeck = true }
                }
            }
            .sheet(isPresented: $showingNewDeck) {
                NewDeckSheet { _ in }
            }
            .sheet(item: $sharingDeck) { ShareDeckSheet(deck: $0) }
            .alert("Rename deck", isPresented: renameAlertPresented) {
                TextField("Deck name", text: $renameText)
                Button("Cancel", role: .cancel) { renamingDeck = nil }
                Button("Save") { commitRename() }
            }
            .alert("Deck duplicated", isPresented: $showingDuplicateResult) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(duplicateMessage ?? "")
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
            // Гейт публикации: тумблер в Settings выключен — объясняем и
            // предлагаем включить прямо отсюда, а не молча прячем действие.
            .alert("Publishing is turned off", isPresented: publishGatePresented) {
                Button("Turn on & publish") {
                    // Fetch-or-insert: на свежей установке (Settings ещё не
                    // открывали) строки нет, и `first?` терял бы флаг молча.
                    let deck = publishGateDeck
                    UserSettings.ensure(in: context).allowPublishing = true
                    do {
                        try context.save()
                        if let deck { publish(deck) }
                    } catch {
                        context.rollback()
                        mutationError = "Publishing is still off because the setting could not be saved. \(error.localizedDescription)"
                        haptics.notify(.error)
                    }
                    publishGateDeck = nil
                }
                Button("Cancel", role: .cancel) { publishGateDeck = nil }
            } message: {
                Text(
                    social.isRemote
                        ? "“Allow publishing my decks” is off in Settings → Community. Turning it on lets you upload selected decks and profile attribution to the community catalog."
                        : "“Allow publishing my decks” is off in Settings → Community. In this build, published decks stay in your Library on this device."
                )
            }
            .confirmationDialog(
                deletingDeck.map { "Delete “\($0.name)”?" } ?? "Delete deck?",
                isPresented: deleteDialogPresented,
                titleVisibility: .visible
            ) {
                Button("Delete deck", role: .destructive) { confirmDelete() }
                Button("Cancel", role: .cancel) { deletingDeck = nil }
            } message: {
                if let deck = deletingDeck {
                    Text("This permanently removes the deck and its \(deck.cards.count) card\(deck.cards.count == 1 ? "" : "s"). This can't be undone.")
                }
            }
        }
    }

    // MARK: Список

    private var deckList: some View {
        ScrollView {
            LazyVStack(spacing: DS.Spacing.s) {
                ForEach(displayedDecks) { deck in
                    deckLink(deck)
                }
                if isSearching && displayedDecks.isEmpty && displayedArchived.isEmpty {
                    Text("No decks match “\(search)”.")
                        .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, DS.Spacing.xl)
                }
                if !displayedArchived.isEmpty {
                    archivedSection
                }
            }
            .padding(DS.Spacing.m)
        }
    }

    private func deckLink(_ deck: Deck) -> some View {
        NavigationLink {
            DeckDetailView(deck: deck)
        } label: {
            DeckRowView(deck: deck)
        }
        .buttonStyle(.plain)
        .contextMenu { deckContextMenu(deck) }
    }

    /// Свёрнутая секция архива внизу списка. Архивные колоды не учатся,
    /// но остаются доступными для просмотра/разархивации.
    private var archivedSection: some View {
        DisclosureGroup(isExpanded: $showingArchived.animation(DS.Motion.snappy)) {
            LazyVStack(spacing: DS.Spacing.s) {
                ForEach(displayedArchived) { deck in
                    deckLink(deck)
                        .opacity(0.72)
                }
            }
            .padding(.top, DS.Spacing.s)
        } label: {
            Label("Archived (\(displayedArchived.count))", systemImage: "archivebox")
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
        }
        .tint(.dsTextSecondary)
        .padding(.top, DS.Spacing.m)
    }

    private var renameAlertPresented: Binding<Bool> {
        Binding(get: { renamingDeck != nil }, set: { if !$0 { renamingDeck = nil } })
    }
    private var deleteDialogPresented: Binding<Bool> {
        Binding(get: { deletingDeck != nil }, set: { if !$0 { deletingDeck = nil } })
    }
    private var publishGatePresented: Binding<Bool> {
        Binding(get: { publishGateDeck != nil }, set: { if !$0 { publishGateDeck = nil } })
    }
    private var mutationErrorPresented: Binding<Bool> {
        Binding(get: { mutationError != nil }, set: { if !$0 { mutationError = nil } })
    }

    private func commitRename() {
        guard let deck = renamingDeck else { return }
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            do {
                try DeckRepository(context: context).rename(deck, to: trimmed)
                haptics.selection()
            } catch {
                mutationError = "“\(deck.name)” was not renamed. \(error.localizedDescription)"
                haptics.notify(.error)
            }
        }
        renamingDeck = nil
    }

    private func confirmDelete() {
        guard let deck = deletingDeck else { return }
        deletingDeck = nil
        Task {
            do {
                if deck.isPublished {
                    try await publishingService.unpublish(deck)
                }
                try DeckRepository(context: context).delete(deck)
                haptics.notify(.warning)
            } catch {
                mutationError = "“\(deck.name)” was not deleted. \(error.localizedDescription)"
                haptics.notify(.error)
            }
        }
    }

    private func duplicate(_ deck: Deck) {
        do {
            let copy = try DeckRepository(context: context).duplicate(deck)
            duplicateMessage = "“\(copy.name)” created with \(copy.cards.count) card\(copy.cards.count == 1 ? "" : "s")."
            haptics.notify(.success)
        } catch {
            duplicateMessage = "Couldn’t duplicate the deck. \(error.localizedDescription)"
            haptics.notify(.error)
        }
        showingDuplicateResult = true
    }

    private func setArchived(_ deck: Deck, _ archived: Bool) {
        do {
            try DeckRepository(context: context).setArchived(deck, archived)
            haptics.selection()
        } catch {
            mutationError = "“\(deck.name)” was not \(archived ? "archived" : "unarchived"). \(error.localizedDescription)"
            haptics.notify(.error)
        }
    }

    private var emptyState: some View {
        VStack(spacing: DS.Spacing.l) {
            Image(systemName: "rectangle.stack.badge.plus")
                .font(.system(size: 52))
                .foregroundStyle(Color.dsTextTertiary)
            VStack(spacing: DS.Spacing.xs) {
                Text("No decks yet").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
                Text("Create your first deck and start learning.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                    .multilineTextAlignment(.center)
            }
            PrimaryActionButton("New deck", systemImage: "plus") { showingNewDeck = true }
                .fixedSize()
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func deckContextMenu(_ deck: Deck) -> some View {
        Button {
            renameText = deck.name
            renamingDeck = deck
        } label: { Label("Rename", systemImage: "pencil") }
        Button {
            duplicate(deck)
        } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
        Button {
            setArchived(deck, !deck.isArchived)
        } label: {
            Label(deck.isArchived ? "Unarchive" : "Archive",
                  systemImage: deck.isArchived ? "tray.and.arrow.up" : "archivebox")
        }
        if !deck.cards.isEmpty {
            Button {
                sharingDeck = deck
            } label: { Label("Share deck…", systemImage: "square.and.arrow.up") }
            Button {
                publishTapped(deck)
            } label: {
                Label(deck.isPublished ? "Unpublish" : "Publish to library",
                      systemImage: deck.isPublished ? "square.and.arrow.up.fill" : "square.and.arrow.up")
            }
        }
        Button(role: .destructive) {
            deletingDeck = deck
        } label: { Label("Delete", systemImage: "trash") }
    }

    // MARK: Публикация

    /// Публикация видна всегда (для колод с карточками); выключенный тумблер
    /// в Settings не прячет действие, а объясняется алертом с прямым включением.
    private func publishTapped(_ deck: Deck) {
        if deck.isPublished {
            unpublish(deck)
        } else if allowPublishing {
            publish(deck)
        } else {
            publishGateDeck = deck
        }
    }

    private var publishingService: DeckPublishingService {
        DeckPublishingService(context: context, social: social, sharing: SharingConfiguration.shared.defaultBackend)
    }

    private func publish(_ deck: Deck) {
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

    private func unpublish(_ deck: Deck) {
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
    DecksHomeView()
        .modelContainer(RecallModelContainer.preview())
}
