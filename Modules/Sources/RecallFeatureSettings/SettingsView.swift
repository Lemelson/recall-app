import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
#if canImport(UIKit)
import UIKit
#endif

/// Экран настроек. Account / General / Notifications / Other + соцсети и версия.
/// Гостевой режим по умолчанию.
public struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.openURL) private var openURL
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
                navStub("Language", systemImage: "globe")
                rowDivider
                navStub("App icon", systemImage: "app.badge")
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
        .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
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
                linkRow("Help center", systemImage: "questionmark.circle", url: "https://recall.app/help")
                rowDivider
                linkRow("Privacy policy", systemImage: "lock", url: "https://recall.app/privacy")
                rowDivider
                linkRow("Terms of use", systemImage: "exclamationmark.square", url: "https://recall.app/terms")
                rowDivider
                linkRow("Rate us", systemImage: "heart", url: "https://apps.apple.com/")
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

    private func navStub(_ title: String, systemImage: String) -> some View {
        Button { } label: { settingRow(title, systemImage: systemImage) }
            .buttonStyle(.plain)
    }

    private func actionRow(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { settingRow(title, systemImage: systemImage) }
            .buttonStyle(.plain)
    }

    private func linkRow(_ title: String, systemImage: String, url: String) -> some View {
        Button { if let u = URL(string: url) { openURL(u) } } label: { settingRow(title, systemImage: systemImage) }
            .buttonStyle(.plain)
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
        ("Liquid Glass study mode", "Reveal answers with a smooth glass morph and rate with haptics."),
        ("Bulk import", "Bring cards in from pasted text or CSV in seconds."),
        ("Spaced repetition", "SM-2 scheduling keeps every card on the right review track.")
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
