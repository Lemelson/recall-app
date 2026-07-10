import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallAI
import RecallSocial
#if canImport(StoreKit)
import StoreKit
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Экран настроек. General / Reminders / AI / Community / Other + соцсети и версия.
/// Гостевой режим по умолчанию.
public struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.openURL) private var openURL
    #if canImport(StoreKit)
    @Environment(\.requestReview) private var requestReview
    #endif
    @Environment(\.authBackend) private var auth
    @Query private var settingsRows: [UserSettings]
    /// Строка профиля — локальный кэш сессии; её ведёт AuthBackend.
    @Query private var profileRows: [UserProfile]

    @State private var showingSignIn = false
    @State private var showingDeleteConfirm = false
    @State private var showingWhatsNew = false
    @State private var copied = false
    @State private var showingNotificationsDenied = false
    @State private var deleteErrorMessage: String?
    @State private var aiKeyInput = ""
    @State private var aiKeyStatus: String?
    private let reminders = ReminderService()
    private let keychain = KeychainStore()

    public init() {}

    private var settings: UserSettings { settingsRows.first ?? UserSettings() }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.l) {
                    profileSection
                    generalSection
                    remindersCard
                    aiSection
                    communitySection
                    otherSection
                    followUs
                    versionFooter
                }
                .padding(DS.Spacing.m)
            }
            .recallScreenBackground()
            .inlineNavTitle("Settings")
            .onAppear(perform: ensureSettings)
            .sheet(isPresented: $showingSignIn) { SignInSheet { _ in } }
            // Право на уведомления могли отозвать в iOS Settings — сверяем тумблер.
            .task { await reconcileReminderAuthorization() }
            .sheet(isPresented: $showingWhatsNew) { WhatsNewSheet() }
            .alert("Delete all data?", isPresented: $showingDeleteConfirm) {
                Button("Delete", role: .destructive, action: deleteAllData)
                Button("Cancel", role: .cancel) {}
            } message: { Text("This permanently removes all decks, cards and progress on this device.") }
            .alert("Notifications are disabled", isPresented: $showingNotificationsDenied) {
                Button("Open Settings", action: openNotificationSettings)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Allow notifications for Recall in iOS Settings to get a daily study reminder.")
            }
            .alert("Couldn't delete everything", isPresented: deleteErrorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deleteErrorMessage ?? "")
            }
        }
    }

    // MARK: Profile

    /// Профиль наверху: вход создаёт офлайн-профиль (подписан честно),
    /// строка ведёт в редактор профиля.
    private var profileSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("PROFILE").font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            Group {
                if let profile = signedInProfile {
                    NavigationLink { ProfileView() } label: {
                        profileRow(profile)
                    }
                } else {
                    Button {
                        haptics.selection()
                        showingSignIn = true
                    } label: {
                        signInRow
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var signedInProfile: UserProfile? {
        profileRows.first { $0.isSignedIn }
    }

    private func profileRow(_ profile: UserProfile) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Text(profile.avatarEmoji)
                .font(.system(size: 24))
                .frame(width: 48, height: 48)
                .background(Color(dsHexString: profile.avatarColorRaw), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                if !auth.isRemote {
                    // Честный бейдж: аккаунт живёт на устройстве, не в облаке.
                    Label("Offline profile", systemImage: "iphone")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.dsTextTertiary)
        }
        .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
    }

    private var signInRow: some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: "person.crop.circle.badge.plus")
                .font(.system(size: 24))
                .frame(width: 48, height: 48)
                .foregroundStyle(Color.dsAccent)
                .background(Color.dsAccent.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("Sign in").font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                Text("Set up your profile — works fully offline")
                    .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.dsTextTertiary)
        }
        .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
    }

    // MARK: General

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("GENERAL").font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            VStack(spacing: 0) {
                NavigationLink { AppearanceView(settings: settings) } label: {
                    settingRow("Appearance", systemImage: "circle.lefthalf.filled", value: settings.theme.title)
                }
                rowDivider
                Toggle(isOn: hapticsBinding) {
                    rowLabel("Haptic feedback", systemImage: "iphone.radiowaves.left.and.right")
                }.tint(.dsAccent).padding(.vertical, 6)
            }
            .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        }
    }

    // MARK: Reminders (standalone card with subtitle, as in reference)

    private var remindersCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: DS.Spacing.s) {
                Image(systemName: settings.remindersEnabled ? "bell.fill" : "bell.slash")
                    .frame(width: 24).foregroundStyle(Color.dsTextPrimary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Reminders").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                    Text("Receive notifications to study cards")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }
                Spacer()
                Toggle("", isOn: remindersBinding).labelsHidden().tint(.dsAccent)
            }
            if settings.remindersEnabled {
                rowDivider.padding(.vertical, DS.Spacing.s)
                DatePicker(
                    selection: reminderTimeBinding,
                    displayedComponents: .hourAndMinute
                ) {
                    rowLabel("Every day at", systemImage: "clock")
                }
                .tint(.dsAccent)
            }
        }
        .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        .animation(DS.Motion.snappy, value: settings.remindersEnabled)
    }

    // MARK: AI

    private var aiSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("AI").font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                HStack(spacing: DS.Spacing.s) {
                    Image(systemName: "key.fill").frame(width: 24).foregroundStyle(Color.dsTextPrimary)
                    SecureField("Personal OpenRouter API key", text: $aiKeyInput)
                        .font(.dsBody)
                        .textContentType(.password)
                        .autocorrectionDisabled()
                        .onSubmit(saveAIKey)
                }
                if let aiKeyStatus {
                    Text(aiKeyStatus)
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }
                rowDivider
                Button {
                    if let url = URL(string: "https://openrouter.ai/keys") { openURL(url) }
                } label: {
                    settingRow("Get a key at openrouter.ai/keys", systemImage: "link")
                }
                .buttonStyle(.plain)
                Text("Paste your key and press Return. It's stored in the device Keychain and used instead of the built-in key; clear the field to go back to the default.")
                    .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            }
            .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        }
    }

    private func loadAIKey() {
        aiKeyInput = keychain.string(for: KeychainStore.Keys.openRouterAPIKey) ?? ""
        refreshAIKeyStatus()
    }

    private func saveAIKey() {
        let trimmed = aiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if trimmed.isEmpty {
                try keychain.remove(KeychainStore.Keys.openRouterAPIKey)
                AIConfiguration.shared.personalKey = nil
            } else {
                try keychain.set(trimmed, for: KeychainStore.Keys.openRouterAPIKey)
                AIConfiguration.shared.personalKey = trimmed
            }
            haptics.notify(.success)
            refreshAIKeyStatus()
        } catch {
            haptics.notify(.error)
            aiKeyStatus = "Couldn't save the key to the Keychain. Try again."
        }
    }

    private func refreshAIKeyStatus() {
        if AIConfiguration.shared.personalKey != nil {
            aiKeyStatus = "Using your personal key."
        } else if AIConfiguration.shared.isEnabled {
            aiKeyStatus = "Using the built-in key."
        } else {
            aiKeyStatus = "AI features are off until a key is added."
        }
    }

    // MARK: Community

    private var communitySection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("COMMUNITY").font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                HStack(spacing: DS.Spacing.s) {
                    Image(systemName: "square.and.arrow.up").frame(width: 24).foregroundStyle(Color.dsTextPrimary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Allow publishing my decks").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                        // Копия описывает, что происходит СЕЙЧАС, без обещаний сервера.
                        Text("Adds “Publish to library” to your decks. Published decks appear in your Library and are visible only to you until the community server launches.")
                            .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                    }
                    Spacer()
                    Toggle("", isOn: publishingBinding).labelsHidden().tint(.dsAccent)
                }
            }
            .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        }
    }

    // MARK: Other

    private var otherSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("OTHER").font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            VStack(spacing: 0) {
                actionRow("What's new", systemImage: "megaphone") { showingWhatsNew = true }
                rowDivider
                navRow("Help center", systemImage: "questionmark.circle") { LegalDocumentView.help }
                rowDivider
                navRow("Privacy policy", systemImage: "lock") { LegalDocumentView.privacy }
                rowDivider
                navRow("Terms of use", systemImage: "exclamationmark.square") { LegalDocumentView.terms }
                rowDivider
                Button(action: rateApp) { settingRow("Rate us", systemImage: "heart") }
                    .buttonStyle(.plain)
                rowDivider
                Button { showingDeleteConfirm = true } label: {
                    rowLabel("Delete data", systemImage: "trash", tint: .red)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        }
    }

    // MARK: Follow us

    private var followUs: some View {
        VStack(spacing: DS.Spacing.m) {
            Text("Follow us").font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
            HStack(spacing: DS.Spacing.m) {
                SocialIcon(brand: .instagram)
                SocialIcon(brand: .tiktok)
                SocialIcon(brand: .youtube)
                SocialIcon(brand: .facebook)
            }
        }
        .padding(.top, DS.Spacing.s)
    }

    // MARK: Version footer

    private var versionFooter: some View {
        VStack(spacing: DS.Spacing.xs) {
            Text("App version: \(appVersion) (\(buildNumber))")
                .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            Text("ID: \(deviceID)")
                .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            Button(action: copyDiagnostics) {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DS.Spacing.m)
    }

    // MARK: Rows

    private func settingRow(_ title: String, systemImage: String, value: String? = nil) -> some View {
        HStack {
            rowLabel(title, systemImage: systemImage)
            Spacer()
            if let value { Text(value).font(.dsCaption).foregroundStyle(Color.dsTextSecondary) }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.dsTextTertiary)
        }
        .padding(.vertical, 8)
    }

    private func rowLabel(_ title: String, systemImage: String, tint: Color = .dsTextPrimary) -> some View {
        HStack(spacing: DS.Spacing.s) {
            Image(systemName: systemImage).frame(width: 24).foregroundStyle(tint)
            Text(title).font(.dsBody).foregroundStyle(tint)
        }
    }

    private func actionRow(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { settingRow(title, systemImage: systemImage) }
            .buttonStyle(.plain)
    }

    private func linkRow(_ title: String, systemImage: String, url: String) -> some View {
        Button { if let u = URL(string: url) { openURL(u) } } label: { settingRow(title, systemImage: systemImage) }
            .buttonStyle(.plain)
    }

    private func navRow<Destination: View>(_ title: String, systemImage: String, @ViewBuilder destination: @escaping () -> Destination) -> some View {
        NavigationLink { destination() } label: { settingRow(title, systemImage: systemImage) }
            .buttonStyle(.plain)
    }

    private func rateApp() {
        haptics.selection()
        #if canImport(StoreKit)
        requestReview()
        #endif
    }

    private var rowDivider: some View { Divider().overlay(Color.dsSeparator) }

    // MARK: Version helpers

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }
    private var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }
    private var deviceID: String {
        String(settings.id.uuidString.prefix(8))
    }

    private func copyDiagnostics() {
        let text = "Recall \(appVersion) (\(buildNumber)) · ID: \(deviceID)"
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
        haptics.selection()
        withAnimation(DS.Motion.snappy) { copied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation { copied = false }
        }
    }

    // MARK: Bindings

    private var hapticsBinding: Binding<Bool> {
        Binding(get: { settings.hapticsEnabled }, set: {
            settings.hapticsEnabled = $0; haptics.isEnabled = $0; try? context.save()
        })
    }

    private var publishingBinding: Binding<Bool> {
        Binding(get: { settings.allowPublishing }, set: {
            settings.allowPublishing = $0; try? context.save()
        })
    }

    private var remindersBinding: Binding<Bool> {
        Binding(get: { settings.remindersEnabled }, set: { enabled in
            if enabled {
                Task { await enableReminders() }
            } else {
                settings.remindersEnabled = false
                try? context.save()
                reminders.cancelDailyReminder()
            }
        })
    }

    /// Включаем оптимистично (системный промпт поверх), но отказ откатывает
    /// тумблер в off и ведёт в системные настройки — «включено» не врёт.
    private func enableReminders() async {
        settings.remindersEnabled = true
        try? context.save()
        if await reminders.requestAuthorization() {
            await reminders.scheduleDailyReminder(hour: settings.reminderHour, minute: settings.reminderMinute)
        } else {
            settings.remindersEnabled = false
            try? context.save()
            haptics.notify(.warning)
            showingNotificationsDenied = true
        }
    }

    /// Право могли отозвать в iOS Settings, пока приложение спало.
    private func reconcileReminderAuthorization() async {
        guard let settings = settingsRows.first, settings.remindersEnabled else { return }
        if await reminders.authorizationState() == .denied {
            settings.remindersEnabled = false
            try? context.save()
            reminders.cancelDailyReminder()
        }
    }

    private func openNotificationSettings() {
        #if canImport(UIKit)
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            openURL(url)
        }
        #endif
    }

    private var deleteErrorBinding: Binding<Bool> {
        Binding(get: { deleteErrorMessage != nil }, set: { if !$0 { deleteErrorMessage = nil } })
    }

    /// Время ежедневного напоминания как Date (только часы/минуты хранятся в настройках).
    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: settings.reminderHour, minute: settings.reminderMinute, second: 0, of: .now
                ) ?? .now
            },
            set: { newValue in
                let comps = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                settings.reminderHour = comps.hour ?? settings.reminderHour
                settings.reminderMinute = comps.minute ?? settings.reminderMinute
                try? context.save()
                let hour = settings.reminderHour
                let minute = settings.reminderMinute
                Task { await reminders.scheduleDailyReminder(hour: hour, minute: minute) }
            }
        )
    }

    private func ensureSettings() {
        if settingsRows.isEmpty {
            context.insert(UserSettings())
            try? context.save()
        }
        haptics.isEnabled = settings.hapticsEnabled
        loadAIKey()
    }

    private func deleteAllData() {
        // Учить больше нечего — напоминание отменяем и гасим тумблер,
        // чтобы UI не обещал уведомления, которых не будет.
        reminders.cancelDailyReminder()
        settingsRows.first?.remindersEnabled = false
        do {
            try context.delete(model: Card.self)
            try context.delete(model: ReviewState.self)
            try context.delete(model: StudySession.self)
            try context.delete(model: ReviewLog.self)
            try context.delete(model: Deck.self)
            try context.save()
            haptics.notify(.warning)
        } catch {
            // Частичный сбой: часть моделей могла удалиться до ошибки — говорим честно.
            haptics.notify(.error)
            deleteErrorMessage = "Some data may not have been deleted (\(error.localizedDescription)). Please try again."
        }
    }
}

/// Простой лист «What's new» (стаб для фазы 1).
struct WhatsNewSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let items: [(String, String)] = [
        ("Deck sharing", "Send any deck as a file via AirDrop or messengers — it opens right into Recall on the other device."),
        ("Adaptive algorithm (FSRS)", "A modern memory model schedules each card for the moment you're about to forget it."),
        ("Real progress stats", "Streaks, an activity heatmap, a 7-day review forecast and your recall rate."),
        ("Library decks with content", "Starter decks now install with all their cards and work fully offline."),
        ("Light theme", "The whole app now adapts to light and dark appearance.")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    ForEach(items, id: \.0) { item in
                        HStack(alignment: .top, spacing: DS.Spacing.m) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Color.dsAccent)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.0).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                                Text(item.1).font(.dsBody).foregroundStyle(Color.dsTextSecondary)
                            }
                        }
                    }
                }
                .padding(DS.Spacing.m)
            }
            .recallScreenBackground()
            .inlineNavTitle("What's new")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
