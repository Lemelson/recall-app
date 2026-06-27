import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices

/// Библиотека сообщества — витрина готовых колод (Noji-style).
/// Сейчас источник — offline-каталог-заглушка `CommunityCatalog`; навигация, поиск,
/// категории и действие «Add to my decks» уже работают, серверный бэкенд (фаза 3)
/// заменит только источник данных.
public struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Query(filter: #Predicate<Deck> { $0.isPublished }, sort: \Deck.publishedAt, order: .reverse)
    private var publishedDecks: [Deck]

    @State private var search = ""
    @State private var selectedCategory: String?
    @State private var detailDeck: CommunityDeck?

    public init() {}

    private var searchResults: [CommunityDeck] { CommunityCatalog.search(search) }
    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    titleBlock
                    searchField
                    categoryChips

                    if isSearching {
                        searchSection
                    } else {
                        if !publishedDecks.isEmpty { publishedSection }
                        if let category = selectedCategory {
                            section(title: category, decks: CommunityCatalog.decks(in: category))
                        } else {
                            section(title: "Popular", decks: CommunityCatalog.popular)
                            ForEach(categoriesWithDecks, id: \.id) { category in
                                section(title: category.title, decks: CommunityCatalog.decks(in: category.id))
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
            .navigationDestination(for: CategoryRoute.self) { route in
                CommunityCategoryListView(title: route.title, decks: CommunityCatalog.decks(in: route.category)) {
                    detailDeck = $0
                }
            }
        }
    }

    // MARK: Header

    private var titleBlock: some View {
        VStack(spacing: 4) {
            Text("Recall decks library")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(Color.dsAccent)
            Text("Explore decks shared by community")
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
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.dsTextTertiary)
                }
            }
        }
        .padding(DS.Spacing.m)
        .background(Color.dsSurfaceElevated, in: Capsule())
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.s) {
                ForEach(CommunityCatalog.categories) { category in
                    let isOn = selectedCategory == category.id
                    Button {
                        haptics.selection()
                        withAnimation(DS.Motion.snappy) {
                            selectedCategory = isOn ? nil : category.id
                        }
                    } label: {
                        Label(category.title, systemImage: category.symbol)
                            .font(.system(size: 16, weight: .semibold))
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

    // MARK: Sections

    private var categoriesWithDecks: [CommunityCategory] {
        CommunityCatalog.categories.filter { !CommunityCatalog.decks(in: $0.id).isEmpty }
    }

    private func section(title: String, decks: [CommunityDeck]) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(title) (\(decks.count))")
                    .font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
                Spacer()
                if decks.count > 2, let category = decks.first?.category {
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
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            HStack(spacing: DS.Spacing.s) {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Color.dsLearning)
                Text(deck.name).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary).lineLimit(2)
            }
            Label("\(deck.cards.count) cards", systemImage: "rectangle.on.rectangle")
                .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            Text("Published").font(.dsCaption).foregroundStyle(Color.dsLearning)
        }
        .padding(DS.Spacing.m)
        .frame(width: 220, alignment: .leading)
        .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .strokeBorder(Color.dsLearning.opacity(0.4), lineWidth: 1)
        )
    }

    // MARK: Actions

    private func install(_ deck: CommunityDeck) {
        do {
            try DeckRepository(context: context).installFromLibrary(name: deck.title, sourceLibraryID: deck.id)
            haptics.notify(.success)
        } catch {
            haptics.notify(.error)
        }
    }
}

/// Маршрут «See all» для конкретной категории.
struct CategoryRoute: Hashable {
    let title: String
    let category: String
}
