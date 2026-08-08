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
    /// Local backend state comes from SwiftData. Remote state is restored and
    /// refreshed through `auth.currentUser()` into `remoteUser` below.
    @Query private var profileRows: [UserProfile]

    @State private var showingSignIn = false
    @State private var showingDeleteConfirm = false
    @State private var showingWhatsNew = false
    @State private var copied = false
    @State private var showingNotificationsDenied = false
    @State private var reminderErrorMessage: String?
    @State private var settingsErrorMessage: String?
    @State private var deleteErrorMessage: String?
    @State private var showingDeleteSuccess = false
    @State private var remoteUser: SocialUser?
    @State private var authStateLoaded = false
    @State private var authErrorMessage: String?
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
            .sheet(isPresented: $showingSignIn) { SignInSheet(onSignedIn: handleSignedIn) }
            // Право на уведомления могли отозвать в iOS Settings — сверяем тумблер.
            .task { await reconcileReminderAuthorization() }
            .task { await refreshAuthUser() }
            .sheet(isPresented: $showingWhatsNew) { WhatsNewSheet() }
            .alert("Delete local data?", isPresented: $showingDeleteConfirm) {
                Button("Delete from this device", role: .destructive, action: deleteAllData)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes decks, cards, study history, settings, the local profile, saved API keys and the saved account session from this device. It does not delete exported files, backups or a cloud account. Delete a cloud account from Profile first.")
            }
            .alert("Notifications are disabled", isPresented: $showingNotificationsDenied) {
                Button("Open Settings", action: openNotificationSettings)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Allow notifications for Recall in iOS Settings to get a daily study reminder.")
            }
            .alert("Couldn't schedule the reminder", isPresented: reminderErrorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(reminderErrorMessage ?? "")
            }
            .alert("Couldn’t save settings", isPresented: settingsErrorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(settingsErrorMessage ?? "Please try again.")
            }
            .alert("Couldn't delete everything", isPresented: deleteErrorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(deleteErrorMessage ?? "")
            }
            .alert("Local data deleted", isPresented: $showingDeleteSuccess) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Recall data, settings, saved keys and the saved account session were removed from this device. Exported files, backups and any cloud account were not deleted.")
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
                if auth.isRemote && !authStateLoaded {
                    HStack {
                        ProgressView()
                        Text("Checking account…")
                            .font(.dsBody)
                            .foregroundStyle(Color.dsTextSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
                } else if let user = signedInUser {
                    NavigationLink {
                        ProfileView(onAuthChanged: handleAuthChanged)
                    } label: {
                        profileRow(user)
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
            if let authErrorMessage {
                HStack {
                    Text(authErrorMessage)
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsError)
                    Spacer()
                    Button("Retry") {
                        Task { await refreshAuthUser() }
                    }
                    .font(.dsCaption.weight(.semibold))
                }
            }
        }
    }

    private var signedInUser: SocialUser? {
        if auth.isRemote { return remoteUser }
        guard let profile = profileRows.first(where: { $0.isSignedIn }) else { return nil }
        return SocialUser(
            id: profile.id,
            email: profile.email,
            displayName: profile.displayName,
            avatarEmoji: profile.avatarEmoji,
            avatarColorRaw: profile.avatarColorRaw,
            bio: profile.bio,
            joinedAt: profile.joinedAt,
            isRemote: false
        )
    }

    private func profileRow(_ profile: SocialUser) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Text(profile.avatarEmoji)
                .font(.system(size: 24))
                .frame(width: 48, height: 48)
                .background(Color(dsHexString: profile.avatarColorRaw), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                if profile.isRemote {
                    Label("Cloud account", systemImage: "cloud")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                } else {
                    // Честный бейдж: аккаунт живёт на устройстве, не в облаке.
                    Label("Offline profile", systemImage: "iphone")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(.footnote, weight: .semibold))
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
                Text(auth.isRemote ? "Sign in" : "Set up offline profile")
                    .font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                Text(auth.isRemote ? "Use your configured community account" : "Stored only on this device")
                    .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(.footnote, weight: .semibold))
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
            // Контент строки — label самого Toggle: VoiceOver читает
            // «Reminders …», а не безымянный переключатель.
            Toggle(isOn: remindersBinding) {
                HStack(spacing: DS.Spacing.s) {
                    Image(systemName: settings.remindersEnabled ? "bell.fill" : "bell.slash")
                        .frame(width: 24).foregroundStyle(Color.dsTextPrimary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Reminders").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                        Text("Receive notifications to study cards")
                            .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                    }
                }
            }
            .tint(.dsAccent)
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
                Text(aiKeyHelp)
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

    private var aiKeyHelp: String {
        if AIConfiguration.shared.personalKey != nil {
            return "Your key is stored in the device Keychain. Clear the field and press Return to remove it."
        }
        if AIConfiguration.shared.isEnabled {
            return "A development key is active in this build. Add a personal key to use your own OpenRouter account."
        }
        return "Paste an OpenRouter key and press Return. Recall stores it in the device Keychain and never adds it to exported decks."
    }

    // MARK: Community

    private var communitySection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("COMMUNITY").font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            // Контент строки — label Toggle: доступное имя вместо немого тумблера.
            Toggle(isOn: publishingBinding) {
                HStack(spacing: DS.Spacing.s) {
                    Image(systemName: "square.and.arrow.up").frame(width: 24).foregroundStyle(Color.dsTextPrimary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Allow publishing my decks").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                        Text(
                            auth.isRemote
                                ? "Publishing uploads the selected deck, cards and profile attribution to the community catalog."
                                : "Published decks stay in your Library on this device. Creating a short deck code is a separate upload."
                        )
                            .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                    }
                }
            }
            .tint(.dsAccent)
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
                    rowLabel("Delete local data", systemImage: "trash", tint: .red)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
            .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        }
    }

    // MARK: Follow us

    /// Секция видна, только если есть подтверждённые аккаунты (SocialLinks):
    /// не ведём пользователя на несуществующие профили.
    @ViewBuilder
    private var followUs: some View {
        if !SocialLinks.verified.isEmpty {
            VStack(spacing: DS.Spacing.m) {
                Text("Follow us").font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                HStack(spacing: DS.Spacing.m) {
                    ForEach(SocialLinks.verified, id: \.self) { brand in
                        SocialIcon(brand: brand)
                    }
                }
            }
            .padding(.top, DS.Spacing.s)
        }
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
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(Color.dsTextTertiary)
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

    private func handleSignedIn(_ user: SocialUser) {
        remoteUser = auth.isRemote ? user : nil
        authStateLoaded = true
        authErrorMessage = nil
    }

    private func handleAuthChanged(_ user: SocialUser?) {
        remoteUser = auth.isRemote ? user : nil
        authStateLoaded = true
        authErrorMessage = nil
    }

    private func refreshAuthUser() async {
        guard auth.isRemote else {
            authStateLoaded = true
            return
        }
        authErrorMessage = nil
        do {
            remoteUser = try await auth.currentUser()
        } catch {
            authErrorMessage = error.localizedDescription
        }
        authStateLoaded = true
    }

    // MARK: Bindings

    private var hapticsBinding: Binding<Bool> {
        Binding(get: { settings.hapticsEnabled }, set: { enabled in
            let previous = settings.hapticsEnabled
            settings.hapticsEnabled = enabled
            do {
                try context.save()
                haptics.isEnabled = enabled
            } catch {
                context.rollback()
                haptics.isEnabled = previous
                settingsErrorMessage = "The haptics preference was not saved. \(error.localizedDescription)"
                haptics.notify(.error)
            }
        })
    }

    private var publishingBinding: Binding<Bool> {
        Binding(get: { settings.allowPublishing }, set: { enabled in
            settings.allowPublishing = enabled
            do {
                try context.save()
            } catch {
                context.rollback()
                settingsErrorMessage = "The publishing preference was not saved. \(error.localizedDescription)"
                haptics.notify(.error)
            }
        })
    }

    private var remindersBinding: Binding<Bool> {
        Binding(get: { settings.remindersEnabled }, set: { enabled in
            if enabled {
                Task { await enableReminders() }
            } else {
                settings.remindersEnabled = false
                do {
                    try context.save()
                    reminders.cancelDailyReminder()
                } catch {
                    context.rollback()
                    reminderErrorMessage = "The reminder is still enabled because the setting could not be saved. \(error.localizedDescription)"
                    haptics.notify(.error)
                }
            }
        })
    }

    /// Включаем оптимистично (системный промпт поверх), но отказ откатывает
    /// тумблер в off и ведёт в системные настройки — «включено» не врёт.
    private func enableReminders() async {
        if await reminders.requestAuthorization() {
            do {
                try await reminders.scheduleDailyReminder(
                    hour: settings.reminderHour,
                    minute: settings.reminderMinute
                )
                settings.remindersEnabled = true
                try context.save()
            } catch {
                context.rollback()
                settings.remindersEnabled = false
                reminders.cancelDailyReminder()
                haptics.notify(.error)
                reminderErrorMessage = error.localizedDescription
            }
        } else {
            settings.remindersEnabled = false
            do {
                try context.save()
            } catch {
                context.rollback()
                settingsErrorMessage = "Notification access is denied, but Recall could not save the reminder toggle state. \(error.localizedDescription)"
            }
            haptics.notify(.warning)
            showingNotificationsDenied = true
        }
    }

    /// Право могли отозвать в iOS Settings, пока приложение спало.
    private func reconcileReminderAuthorization() async {
        guard let settings = settingsRows.first, settings.remindersEnabled else { return }
        if await reminders.authorizationState() == .denied {
            settings.remindersEnabled = false
            do {
                try context.save()
            } catch {
                context.rollback()
                settingsErrorMessage = "Notification access is denied, but Recall could not save the reminder toggle state. \(error.localizedDescription)"
            }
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

    private var reminderErrorBinding: Binding<Bool> {
        Binding(get: { reminderErrorMessage != nil }, set: { if !$0 { reminderErrorMessage = nil } })
    }

    private var settingsErrorBinding: Binding<Bool> {
        Binding(get: { settingsErrorMessage != nil }, set: { if !$0 { settingsErrorMessage = nil } })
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
                let hour = comps.hour ?? settings.reminderHour
                let minute = comps.minute ?? settings.reminderMinute
                let previousHour = settings.reminderHour
                let previousMinute = settings.reminderMinute
                Task {
                    do {
                        try await reminders.scheduleDailyReminder(hour: hour, minute: minute)
                        settings.reminderHour = hour
                        settings.reminderMinute = minute
                        try context.save()
                    } catch {
                        context.rollback()
                        try? await reminders.scheduleDailyReminder(
                            hour: previousHour,
                            minute: previousMinute
                        )
                        haptics.notify(.error)
                        reminderErrorMessage = error.localizedDescription
                    }
                }
            }
        )
    }

    private func ensureSettings() {
        // Общий fetch-or-insert с гейтами публикации (UserSettings.ensure).
        UserSettings.ensure(in: context)
        do {
            try context.save()
        } catch {
            context.rollback()
            settingsErrorMessage = "Recall could not initialize settings. \(error.localizedDescription)"
        }
        haptics.isEnabled = settings.hapticsEnabled
        loadAIKey()
    }

    private func deleteAllData() {
        // Учить больше нечего — напоминание отменяем и гасим тумблер,
        // чтобы UI не обещал уведомления, которых не будет.
        reminders.cancelDailyReminder()
        do {
            try DataErasureService(context: context).eraseAll()
            try keychain.remove(KeychainStore.Keys.openRouterAPIKey)
            try KeychainAuthSessionStore().clear()
            AIConfiguration.shared.personalKey = nil
            aiKeyInput = ""
            remoteUser = nil
            authStateLoaded = true

            let defaults = UserDefaults.standard
            [
                "hasCompletedOnboarding",
                "lastSeenWhatsNewVersion",
                "hasSeenStudyTutorial",
                "recall.social.ownerKey",
            ].forEach(defaults.removeObject(forKey:))

            // Keep the Settings screen usable immediately after erasure while
            // resetting every preference to its documented default.
            UserSettings.ensure(in: context)
            try context.save()
            haptics.notify(.warning)
            refreshAIKeyStatus()
            showingDeleteSuccess = true
        } catch {
            haptics.notify(.error)
            deleteErrorMessage = "Recall couldn’t finish every deletion step. Some local data may already be gone; exported files and any cloud account were not changed. \(error.localizedDescription)"
        }
    }
}

#Preview {
    SettingsView()
        .modelContainer(RecallModelContainer.preview())
}
