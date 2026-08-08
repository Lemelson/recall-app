import SwiftUI
import SwiftData
import os
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing
import RecallSocial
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
            // SocialStack is the single composition point: valid HTTPS
            // Supabase settings enable remote auth/community; otherwise the
            // complete local SwiftData implementations stay active.
            let social = SocialStack.makeBackends(context: container.mainContext)
            RootTabView()
                .modelContainer(container)
                .environment(\.haptics, haptics)
                .environment(\.isPersistentStore, isPersistent)
                .environment(\.authBackend, social.auth)
                .environment(\.socialBackend, social.social)
                .environment(\.communityCatalog, BundledCatalog())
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

    // Онбординг — один раз на устройство; «What's new» — один раз на версию.
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage("lastSeenWhatsNewVersion") private var lastSeenWhatsNewVersion = ""

    @State private var selectedTab: AppTab = .home
    @State private var openedDeckMessage: String?
    @State private var showingOpenedDeck = false
    @State private var showingWhatsNew = false
    /// Файл, открытый во время онбординга: tabs ещё не смонтированы,
    /// импортируем сразу после completeOnboarding(), а не роняем молча.
    @State private var pendingImportURL: URL?

    // .system — единый дефолт темы (тот же, что в UserSettings и декодере AppTheme).
    private var theme: AppTheme { settingsRows.first?.theme ?? .system }

    var body: some View {
        Group {
            if hasCompletedOnboarding {
                tabs
            } else {
                OnboardingView(onFinish: completeOnboarding)
            }
        }
        .preferredColorScheme(theme.colorScheme)
        .onAppear { haptics.isEnabled = settingsRows.first?.hapticsEnabled ?? true }
        // Тумблер могли переключить на другом экране (Settings) — синхронизируемся
        // по факту изменения, а не только при появлении.
        .onChange(of: settingsRows.first?.hapticsEnabled) { _, enabled in
            haptics.isEnabled = enabled ?? true
        }
        // Файл .recalldeck/.json (AirDrop/Files/мессенджер) становится колодой.
        // Хук — на внешнем контейнере: он существует и во время онбординга,
        // когда tabs не смонтированы (хук на tabs молча терял бы файл).
        .onOpenURL { url in
            if hasCompletedOnboarding {
                importDeckFile(url)
            } else {
                pendingImportURL = url
            }
        }
        .alert("Deck import", isPresented: $showingOpenedDeck) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(openedDeckMessage ?? "")
        }
    }

    private var tabs: some View {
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
        // Тап по напоминанию открывает Home — там точки входа в учёбу.
        .onReceive(NotificationCenter.default.publisher(for: NotificationCoordinator.openHomeTab)) { _ in
            selectedTab = .home
        }
        .onAppear(perform: presentWhatsNewIfNeeded)
        .sheet(isPresented: $showingWhatsNew) { WhatsNewSheet() }
    }

    /// Онбординг засчитывает и текущую версию «What's new»: свежий пользователь
    /// только что увидел возможности — дублировать их листом сразу же незачем.
    private func completeOnboarding() {
        hasCompletedOnboarding = true
        lastSeenWhatsNewVersion = WhatsNewSheet.appVersion
        // Файл, открытый во время онбординга, импортируем сейчас — не теряем.
        if let url = pendingImportURL {
            pendingImportURL = nil
            importDeckFile(url)
        }
    }

    /// Авто-показ «What's new» один раз после обновления версии.
    /// Версия записывается сразу: повторные onAppear не должны спамить лист.
    private func presentWhatsNewIfNeeded() {
        guard hasCompletedOnboarding else { return }
        let version = WhatsNewSheet.appVersion
        guard lastSeenWhatsNewVersion != version else { return }
        lastSeenWhatsNewVersion = version
        showingWhatsNew = true
    }

    private func importDeckFile(_ url: URL) {
        // .json принимается наравне с .recalldeck — как в file picker библиотеки.
        let ext = url.pathExtension.lowercased()
        guard ext == RecallDeckFile.fileExtension || ext == "json" else { return }
        // Импорт и текст алерта — общий helper с LibraryView.
        let outcome = DeckSharingService(context: context).importDeckFile(at: url)
        openedDeckMessage = outcome.message
        haptics.notify(outcome.success ? .success : .error)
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
