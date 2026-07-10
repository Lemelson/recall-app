import SwiftUI
import SwiftData
import os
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
/// При сбое открытия базы НЕ падает в in-memory молча: показывает блокирующий
/// recovery-экран, все пути из которого — явный выбор пользователя.
public struct RecallRootView: View {
    /// Итог сборки хранилища. isPersistent прокидывается в environment,
    /// чтобы фичи могли баннерить «изменения не сохраняются».
    private enum StoreState {
        case loaded(ModelContainer, isPersistent: Bool)
        case failed(any Error)
    }

    private static let log = Logger(subsystem: "com.recall.app", category: "startup")

    @State private var storeState: StoreState
    @State private var haptics = HapticsService()

    @MainActor
    public init() {
        RecallBootstrap.configure()
        NotificationCoordinator.shared.activate()
        _storeState = State(initialValue: Self.openStore())
    }

    public var body: some View {
        switch storeState {
        case .loaded(let container, let isPersistent):
            RootTabView()
                .modelContainer(container)
                .environment(\.haptics, haptics)
                .environment(\.isPersistentStore, isPersistent)
                .tint(.dsAccent)
        case .failed(let error):
            StoreRecoveryView(error: error) { handle($0) }
                .tint(.dsAccent)
        }
    }

    private static func openStore() -> StoreState {
        do {
            return .loaded(try RecallModelContainer.make(), isPersistent: true)
        } catch {
            // fault: данные пользователя недоступны — важнейший сигнал диагностики.
            log.fault("Persistent store failed to open: \(String(describing: error))")
            return .failed(error)
        }
    }

    private func handle(_ choice: StoreRecoveryChoice) {
        switch choice {
        case .retry:
            storeState = Self.openStore()
        case .reset:
            do {
                try RecallModelContainer.destroyPersistentStore()
                storeState = Self.openStore()
            } catch {
                Self.log.fault("Store reset failed: \(String(describing: error))")
                storeState = .failed(error)
            }
        case .continueInMemory:
            do {
                storeState = .loaded(try RecallModelContainer.make(inMemory: true), isPersistent: false)
            } catch {
                Self.log.fault("In-memory fallback failed: \(String(describing: error))")
                storeState = .failed(error)
            }
        }
    }
}

/// Вкладки приложения (для программного переключения по тапу на уведомление).
private enum AppTab: Hashable {
    case home, library, progress, settings
}

/// Таб-навигация. Вынесена отдельно, чтобы иметь доступ к modelContainer через @Query.
struct RootTabView: View {
    @Query private var settingsRows: [UserSettings]
    @Environment(\.haptics) private var haptics
    @Environment(\.modelContext) private var context

    @State private var selectedTab: AppTab = .home
    @State private var openedDeckMessage: String?
    @State private var showingOpenedDeck = false

    private var theme: AppTheme { settingsRows.first?.theme ?? .dark }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                DecksHomeView()
            }
            Tab("Library", systemImage: "books.vertical.fill", value: AppTab.library) {
                LibraryView()
            }
            Tab("Progress", systemImage: "chart.bar.fill", value: AppTab.progress) {
                StatsView()
            }
            Tab("Settings", systemImage: "gearshape.fill", value: AppTab.settings) {
                SettingsView()
            }
        }
        .preferredColorScheme(theme.colorScheme)
        .onAppear { haptics.isEnabled = settingsRows.first?.hapticsEnabled ?? true }
        // Тап по напоминанию открывает Home — там точки входа в учёбу.
        .onReceive(NotificationCenter.default.publisher(for: NotificationCoordinator.openHomeTab)) { _ in
            selectedTab = .home
        }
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
