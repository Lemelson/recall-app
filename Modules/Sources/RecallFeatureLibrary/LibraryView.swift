import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing
import RecallSocial

/// Библиотека — кураторские стартовые колоды (устанавливаются целиком, офлайн)
/// плюс обмен колодами (файл .recalldeck / код) и лидерборд стриков.
/// Каталог приходит через Environment-шов CatalogProviding: серверный каталог
/// в будущем заменит только провайдера, не UI.
public struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.communityCatalog) private var catalog
    @Environment(\.socialBackend) private var social
    @Query(filter: #Predicate<Deck> { $0.isPublished }, sort: \Deck.publishedAt, order: .reverse)
    private var publishedDecks: [Deck]

    @State private var search = ""
    @State private var selectedCategory: String?
    @State private var detailDeck: CommunityDeck?
    @State private var publishedSheetDeck: Deck?
    @State private var importingFile = false
    @State private var enteringCode = false
    @State private var showingLeaderboard = false
    @State private var importMessage: String?
    @State private var showingImportResult = false
    @State private var remoteDecks: [CommunityDeck] = []
    @State private var remoteCatalogError: String?

    public init() {}

    private var visibleDecks: [CommunityDeck] {
        CommunityCatalogMerge.merge(bundled: catalog.decks, remote: remoteDecks)
    }
    private var searchResults: [CommunityDeck] {
        CommunityCatalogMerge.search(search, in: visibleDecks)
    }
    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    titleBlock
                    searchField
                    shareImportRow
                    if let notice = catalog.availabilityNotice {
                        catalogNotice(notice)
                    }
                    if let remoteCatalogError {
                        catalogNotice(remoteCatalogError)
                    }
                    leaderboardRow
                    categoryChips

                    if isSearching {
                        searchSection
                    } else {
                        if !publishedDecks.isEmpty { publishedSection }
                        if let category = selectedCategory {
                            section(
                                title: category,
                                decks: visibleDecks.filter { $0.category == category },
                                category: category
                            )
                        } else {
                            // «Starter decks» — кураторская витрина; выдуманной
                            // «популярности» без сервера нет и не показываем.
                            // category: nil — «See all» ведёт на ВЕСЬ агрегат,
                            // а не на категорию первой колоды секции.
                            section(title: "Starter decks", decks: visibleDecks, category: nil)
                            ForEach(categoriesWithDecks, id: \.id) { category in
                                section(
                                    title: category.title,
                                    decks: visibleDecks.filter { $0.category == category.id },
                                    category: category.id
                                )
                            }
                        }
                    }
                }
                .padding(DS.Spacing.m)
                .padding(.bottom, DS.Spacing.xl)
            }
            .recallScreenBackground()
            .hiddenNavBar()
            .sheet(item: $detailDeck) { deck in
                CommunityDeckDetailView(deck: deck) { install(deck) }
            }
            .sheet(item: $publishedSheetDeck) { deck in
                PublishedDeckSheet(deck: deck)
            }
            .sheet(isPresented: $enteringCode) {
                AddByCodeSheet { name in
                    importMessage = "“\(name)” added to your decks."
                    showingImportResult = true
                }
            }
            .sheet(isPresented: $showingLeaderboard) {
                StreakLeaderboardView()
            }
            .fileImporter(isPresented: $importingFile, allowedContentTypes: deckFileTypes) { result in
                importFile(result)
            }
            .alert("Deck import", isPresented: $showingImportResult) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importMessage ?? "")
            }
            .navigationDestination(for: CategoryRoute.self) { route in
                CommunityCategoryListView(
                    title: route.title,
                    // nil-категория — агрегат «Starter decks» целиком.
                    decks: route.category.map { category in
                        visibleDecks.filter { $0.category == category }
                    } ?? visibleDecks
                ) {
                    detailDeck = $0
                }
            }
            .task(id: social.isRemote) {
                await loadRemoteCatalog()
            }
        }
    }

    // MARK: Header

    private var titleBlock: some View {
        VStack(spacing: 4) {
            Text("Recall decks library")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Color.dsAccent)
            Text("Starter decks, plus decks your friends share with you")
                .font(.dsBody)
                .foregroundStyle(Color.dsTextPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, DS.Spacing.s)
    }

    private var searchField: some View {
        HStack(spacing: DS.Spacing.s) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.dsTextSecondary)
            TextField("Search decks", text: $search)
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
        .padding(DS.Spacing.m)
        .background(Color.dsSurfaceElevated, in: Capsule())
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.s) {
                ForEach(visibleCategories) { category in
                    let isOn = selectedCategory == category.id
                    Button {
                        haptics.selection()
                        withAnimation(DS.Motion.snappy) {
                            selectedCategory = isOn ? nil : category.id
                        }
                    } label: {
                        Label(category.title, systemImage: category.symbol)
                            .font(.system(.callout, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, DS.Spacing.l)
                            .padding(.vertical, DS.Spacing.m)
                            .background(
                                LinearGradient(
                                    colors: [category.tint, category.tint.opacity(0.7)],
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                ),
                                in: RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous)
                                    .strokeBorder(.white.opacity(isOn ? 0.9 : 0), lineWidth: 2)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func catalogNotice(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.dsCaption)
            .foregroundStyle(.orange)
            .padding(DS.Spacing.s)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.dsSurfaceElevated,
                in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous)
            )
    }

    /// Обмен колодами: файл от друга или код. Работает без аккаунтов.
    private var shareImportRow: some View {
        HStack(spacing: DS.Spacing.s) {
            importButton("Import file", subtitle: ".recalldeck from a friend", systemImage: "arrow.down.doc.fill") {
                importingFile = true
            }
            importButton("Add by code", subtitle: "8-character deck code", systemImage: "number") {
                enteringCode = true
            }
        }
    }

    /// Вход в лидерборд стриков.
    private var leaderboardRow: some View {
        Button {
            haptics.selection()
            showingLeaderboard = true
        } label: {
            HStack(spacing: DS.Spacing.m) {
                Image(systemName: "flame.fill")
                    .font(.system(.title3, weight: .semibold))
                    .foregroundStyle(Color.dsAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Streak leaderboard").font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                    Text(
                        social.isRemote
                            ? "Community streaks from completed study sessions"
                            : "Your real streak vs clearly marked sample entries"
                    )
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(Color.dsTextTertiary)
            }
            .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        }
        .buttonStyle(.plain)
    }

    private func importButton(_ title: String, subtitle: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button {
            haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Image(systemName: systemImage)
                    .font(.system(.title3, weight: .semibold))
                    .foregroundStyle(Color.dsAccent)
                Text(title).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                Text(subtitle).font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        }
        .buttonStyle(.plain)
    }

    // MARK: Sections

    private var categoriesWithDecks: [CommunityCategory] {
        visibleCategories.filter { category in
            visibleDecks.contains { $0.category == category.id }
        }
    }

    private var visibleCategories: [CommunityCategory] {
        var result = catalog.categories
        var ids = Set(result.map(\.id))
        for deck in remoteDecks where ids.insert(deck.category).inserted {
            result.append(CommunityCategory(
                id: deck.category,
                title: deck.category,
                symbol: deck.symbol,
                tintHex: deck.tintHex
            ))
        }
        return result
    }

    /// `category: nil` — кросс-категорийная секция («Starter decks»):
    /// маршрут «See all» покажет весь агрегат каталога.
    private func section(title: String, decks: [CommunityDeck], category: String?) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(title) (\(decks.count))")
                    .font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
                Spacer()
                if decks.count > 2 {
                    NavigationLink(value: CategoryRoute(title: title, category: category)) {
                        Text("See all").font(.dsCaption).foregroundStyle(Color.dsAccent)
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Spacing.m) {
                    ForEach(decks) { deck in
                        CommunityDeckCard(deck: deck) { detailDeck = deck }
                    }
                }
            }
        }
    }

    private var searchSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.m) {
            Text("Results (\(searchResults.count))")
                .font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            if searchResults.isEmpty {
                Text("No decks match “\(search)”.")
                    .font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                    .padding(.vertical, DS.Spacing.l)
            } else {
                ForEach(searchResults) { deck in
                    CommunityDeckCard(deck: deck, width: nil) { detailDeck = deck }
                }
            }
        }
    }

    private var publishedSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("Your published decks (\(publishedDecks.count))")
                .font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            Text(social.isRemote
                 ? "Published to the community catalog."
                 : "Stored only in your Library on this device.")
                .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Spacing.m) {
                    ForEach(publishedDecks) { deck in
                        publishedCard(deck)
                    }
                }
            }
        }
    }

    private func publishedCard(_ deck: Deck) -> some View {
        Button {
            haptics.selection()
            publishedSheetDeck = deck
        } label: {
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                HStack(spacing: DS.Spacing.s) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.dsLearning)
                    Text(deck.name).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary).lineLimit(2)
                }
                Label("\(deck.cards.count) cards", systemImage: "rectangle.on.rectangle")
                    .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                HStack {
                    Text("Published").font(.dsCaption).foregroundStyle(Color.dsLearning)
                    if let code = deck.shareCode {
                        Text("· \(code)")
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.dsTextSecondary)
                    }
                }
            }
            .padding(DS.Spacing.m)
            .frame(width: 220, alignment: .leading)
            .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                    .strokeBorder(Color.dsLearning.opacity(0.4), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: Actions

    private var deckFileTypes: [UTType] { [.recallDeck, .json] }

    /// Установка стартовой колоды — целиком, со всеми карточками.
    @discardableResult
    private func install(_ deck: CommunityDeck) -> Bool {
        do {
            _ = try DeckSharingService(context: context).install(deck.installPayload, sourceLibraryID: deck.id)
            haptics.notify(.success)
            return true
        } catch {
            haptics.notify(.error)
            return false
        }
    }

    private func loadRemoteCatalog() async {
        guard social.isRemote else {
            remoteDecks = []
            remoteCatalogError = nil
            return
        }
        do {
            remoteDecks = try await social.catalog()
            remoteCatalogError = nil
        } catch {
            remoteDecks = []
            remoteCatalogError = "Couldn’t load community decks. Offline starter decks are still available."
        }
    }

    /// Импорт и текст алерта — общий helper с onOpenURL (RecallRootView).
    private func importFile(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            let outcome = DeckSharingService(context: context).importDeckFile(at: url)
            importMessage = outcome.message
            haptics.notify(outcome.success ? .success : .error)
        case .failure(let error):
            importMessage = error.localizedDescription
            haptics.notify(.error)
        }
        showingImportResult = true
    }
}

/// Маршрут «See all»: конкретная категория либо (category == nil)
/// кросс-категорийный агрегат всех стартовых колод.
struct CategoryRoute: Hashable {
    let title: String
    let category: String?
}

#Preview {
    LibraryView()
        .modelContainer(RecallModelContainer.preview())
}
