import SwiftUI
import SwiftData
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing
import RecallFeatureDecks
import RecallFeatureLibrary
import RecallFeatureStats
import RecallFeatureSettings

/// Корневой view приложения: собирает стек хранения, регистрирует плагины,
/// инжектит сервисы и строит стеклянную таб-навигацию (Liquid Glass из коробки).
public struct RecallRootView: View {
    @State private var container: ModelContainer
    @State private var haptics = HapticsService()

    public init() {
        RecallBootstrap.configure()
        // Контейнер строится один раз; при сбое — in-memory, чтобы приложение не падало.
        if let made = try? RecallModelContainer.make() {
            _container = State(initialValue: made)
        } else {
            _container = State(initialValue: try! RecallModelContainer.make(inMemory: true))
        }
    }

    public var body: some View {
        RootTabView()
            .modelContainer(container)
            .environment(\.haptics, haptics)
            .tint(.dsAccent)
    }
}

/// Таб-навигация. Вынесена отдельно, чтобы иметь доступ к modelContainer через @Query.
struct RootTabView: View {
    @Query private var settingsRows: [UserSettings]
    @Environment(\.haptics) private var haptics
    @Environment(\.modelContext) private var context

    @State private var openedDeckMessage: String?
    @State private var showingOpenedDeck = false

    private var theme: AppTheme { settingsRows.first?.theme ?? .dark }

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") {
                DecksHomeView()
            }
            Tab("Library", systemImage: "books.vertical.fill") {
                LibraryView()
            }
            Tab("Progress", systemImage: "chart.bar.fill") {
                StatsView()
            }
            Tab("Settings", systemImage: "gearshape.fill") {
                SettingsView()
            }
        }
        .preferredColorScheme(theme.colorScheme)
        .onAppear { haptics.isEnabled = settingsRows.first?.hapticsEnabled ?? true }
        // Файл .recalldeck, открытый через AirDrop/Files/мессенджер, становится новой колодой.
        .onOpenURL { url in importDeckFile(url) }
        .alert("Deck import", isPresented: $showingOpenedDeck) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(openedDeckMessage ?? "")
        }
    }

    private func importDeckFile(_ url: URL) {
        guard url.pathExtension.lowercased() == RecallDeckFile.fileExtension else { return }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        do {
            let shared = try RecallDeckFile.decode(try Data(contentsOf: url))
            let deck = try DeckSharingService(context: context).install(shared)
            openedDeckMessage = "“\(deck.name)” added to your decks (\(deck.cards.count) cards)."
            haptics.notify(.success)
        } catch {
            openedDeckMessage = error.localizedDescription
            haptics.notify(.error)
        }
        showingOpenedDeck = true
    }
}

private extension AppTheme {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}
