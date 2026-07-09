import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
#if canImport(StoreKit)
import StoreKit
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Экран настроек. Account / General / Notifications / Other + соцсети и версия.
/// Гостевой режим по умолчанию.
public struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.openURL) private var openURL
    #if canImport(StoreKit)
    @Environment(\.requestReview) private var requestReview
    #endif
    @Query private var settingsRows: [UserSettings]

    @State private var showingDeleteConfirm = false
    @State private var showingWhatsNew = false
    @State private var copied = false
    private let reminders = ReminderService()

    public init() {}

    private var settings: UserSettings { settingsRows.first ?? UserSettings() }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: DS.Spacing.l) {
                    generalSection
                    remindersCard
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
            .sheet(isPresented: $showingWhatsNew) { WhatsNewSheet() }
            .alert("Delete all data?", isPresented: $showingDeleteConfirm) {
                Button("Delete", role: .destructive, action: deleteAllData)
                Button("Cancel", role: .cancel) {}
            } message: { Text("This permanently removes all decks, cards and progress on this device.") }
        }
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

    // MARK: Community

    private var communitySection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text("COMMUNITY").font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            VStack(alignment: .leading, spacing: DS.Spacing.s) {
                HStack(spacing: DS.Spacing.s) {
                    Image(systemName: "square.and.arrow.up").frame(width: 24).foregroundStyle(Color.dsTextPrimary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Allow publishing my decks").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                        Text("Let you share decks to the community library")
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
            settings.remindersEnabled = enabled; try? context.save()
            Task {
                if enabled {
                    if await reminders.requestAuthorization() {
                        await reminders.scheduleDailyReminder(hour: settings.reminderHour, minute: settings.reminderMinute)
                    }
                } else {
                    reminders.cancelDailyReminder()
                }
            }
        })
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
    }

    private func deleteAllData() {
        try? context.delete(model: Card.self)
        try? context.delete(model: ReviewState.self)
        try? context.delete(model: StudySession.self)
        try? context.delete(model: ReviewLog.self)
        try? context.delete(model: Deck.self)
        try? context.save()
        haptics.notify(.warning)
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
