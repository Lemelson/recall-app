import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSocial

/// Профиль: имя, эмодзи-аватар, цвет, био, дата регистрации, выход.
/// Работает только с AuthBackend — сегодня это офлайн-профиль на устройстве
/// (подписан честно), после подключения сервера экран не меняется.
struct ProfileView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.authBackend) private var auth
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var user: SocialUser?
    @State private var displayName = ""
    @State private var avatarEmoji = SocialUser.defaultAvatarEmoji
    @State private var avatarColorRaw = SocialUser.defaultAvatarColorRaw
    @State private var bio = ""
    @State private var saving = false
    @State private var saved = false
    @State private var errorMessage: String?
    @State private var confirmingSignOut = false
    @State private var confirmingDeleteAccount = false
    @State private var deletingAccount = false

    let onAuthChanged: (SocialUser?) -> Void

    init(onAuthChanged: @escaping (SocialUser?) -> Void) {
        self.onAuthChanged = onAuthChanged
    }

    /// Кураторская сетка эмодзи для аватара.
    private static let avatarEmojis: [String] = [
        "🦊", "🐼", "🦉", "🐸", "🐙", "🦋", "🐯", "🦄",
        "🐧", "🐢", "🦜", "🐝", "🦁", "🐳", "🦔", "🐨",
        "🌵", "🍄", "🌙", "⚡️", "🔥", "🌊", "🎯", "🚀",
    ]
    private static let adaptivePickerColumns = [
        GridItem(.adaptive(minimum: 44, maximum: 56), spacing: DS.Spacing.s)
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: DS.Spacing.l) {
                avatarPreview
                nameCard
                emojiCard
                colorCard
                bioCard
                metaCard

                if let errorMessage {
                    Text(errorMessage).font(.dsCaption).foregroundStyle(Color.dsError)
                }

                PrimaryActionButton(
                    saving ? "Saving…" : (saved ? "Saved" : "Save changes"),
                    systemImage: saved ? "checkmark" : "checkmark.circle.fill",
                    tint: saved ? .dsSuccess : .dsAccent
                ) { save() }
                .disabled(saving || deletingAccount || !hasChanges)
                .opacity(hasChanges || saved ? 1 : 0.5)

                Button(role: .destructive) {
                    confirmingSignOut = true
                } label: {
                    Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.dsBody)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, DS.Spacing.s)
                }
                .buttonStyle(.glass)
                .tint(.dsError)
                .disabled(saving || deletingAccount)

                Button(role: .destructive) {
                    confirmingDeleteAccount = true
                } label: {
                    Label(
                        deletingAccount ? "Deleting account…" : "Delete account",
                        systemImage: "person.crop.circle.badge.minus"
                    )
                    .font(.dsBody)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, DS.Spacing.s)
                }
                .buttonStyle(.glass)
                .tint(.dsError)
                .disabled(saving || deletingAccount)
                .accessibilityHint("Permanently removes this profile after confirmation")
            }
            .padding(DS.Spacing.m)
        }
        .recallScreenBackground()
        .inlineNavTitle("Profile")
        .task { await load() }
        .confirmationDialog("Sign out?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { signOut() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(signOutMessage)
        }
        .confirmationDialog(
            auth.isRemote ? "Delete cloud account?" : "Delete offline profile?",
            isPresented: $confirmingDeleteAccount,
            titleVisibility: .visible
        ) {
            Button("Delete account permanently", role: .destructive) { deleteAccount() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteAccountMessage)
        }
    }

    // MARK: Секции

    private var avatarPreview: some View {
        VStack(spacing: DS.Spacing.s) {
            Text(avatarEmoji)
                .font(.system(size: 44))
                .frame(width: 88, height: 88)
                .background(Color(dsHexString: avatarColorRaw), in: Circle())
            if !auth.isRemote {
                // Честная пометка: аккаунт не облачный.
                Label("Offline profile — stored on this device", systemImage: "iphone")
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextSecondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, DS.Spacing.s)
    }

    private var nameCard: some View {
        card("NAME") {
            TextField("Display name", text: $displayName)
                .font(.dsBody)
                .foregroundStyle(Color.dsTextPrimary)
                .autocorrectionDisabled()
        }
    }

    private var emojiCard: some View {
        card("AVATAR") {
            LazyVGrid(columns: Self.adaptivePickerColumns, spacing: DS.Spacing.s) {
                ForEach(Self.avatarEmojis, id: \.self) { emoji in
                    Button {
                        haptics.selection()
                        avatarEmoji = emoji
                    } label: {
                        Text(emoji)
                            .font(.system(size: 24))
                            .frame(width: 44, height: 44)
                            .background(
                                Circle().fill(avatarEmoji == emoji ? Color.dsAccent.opacity(0.22) : .clear)
                            )
                            .overlay(
                                Circle().strokeBorder(
                                    avatarEmoji == emoji ? Color.dsAccent : .clear, lineWidth: 2
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Avatar \(emoji)")
                    .accessibilityAddTraits(avatarEmoji == emoji ? .isSelected : [])
                }
            }
        }
    }

    private var colorCard: some View {
        card("COLOR") {
            LazyVGrid(columns: Self.adaptivePickerColumns, spacing: DS.Spacing.s) {
                ForEach(DSAvatarPalette.hexStrings, id: \.self) { hex in
                    Button {
                        haptics.selection()
                        avatarColorRaw = hex
                    } label: {
                        Circle()
                            .fill(Color(dsHexString: hex))
                            .frame(width: 32, height: 32)
                            .overlay(
                                Circle().strokeBorder(.white.opacity(avatarColorRaw == hex ? 0.9 : 0), lineWidth: 2)
                            )
                            .overlay(
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                                    .opacity(avatarColorRaw == hex ? 1 : 0)
                            )
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(DSAvatarPalette.accessibilityName(for: hex)) avatar color")
                    .accessibilityAddTraits(avatarColorRaw == hex ? .isSelected : [])
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var bioCard: some View {
        card("BIO") {
            TextField("A line about you (optional)", text: $bio, axis: .vertical)
                .font(.dsBody)
                .foregroundStyle(Color.dsTextPrimary)
                .lineLimit(2...4)
        }
    }

    private var metaCard: some View {
        card("ACCOUNT") {
            VStack(spacing: DS.Spacing.s) {
                if let email = user?.email {
                    row("Email", value: email, systemImage: "envelope")
                    Divider().overlay(Color.dsSeparator)
                }
                if let joinedAt = user?.joinedAt {
                    row("Joined", value: joinedAt.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                }
            }
        }
    }

    private func card(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            Text(title).font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .recallCard(padding: DS.Spacing.m, fill: .dsSurface)
        }
    }

    private func row(_ title: String, value: String, systemImage: String) -> some View {
        HStack(spacing: DS.Spacing.s) {
            Image(systemName: systemImage).frame(width: 24).foregroundStyle(Color.dsTextPrimary)
            Text(title).font(.dsBody).foregroundStyle(Color.dsTextPrimary)
            Spacer()
            Text(value).font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
        }
    }

    // MARK: Действия

    private var hasChanges: Bool {
        guard let user else { return false }
        return displayName.trimmingCharacters(in: .whitespacesAndNewlines) != user.displayName
            || avatarEmoji != user.avatarEmoji
            || avatarColorRaw != user.avatarColorRaw
            || bio.trimmingCharacters(in: .whitespacesAndNewlines) != (user.bio ?? "")
    }

    private func load() async {
        do {
            guard let current = try await auth.currentUser() else {
                onAuthChanged(nil)
                dismiss()
                return
            }
            user = current
            displayName = current.displayName
            avatarEmoji = current.avatarEmoji
            avatarColorRaw = current.avatarColorRaw
            bio = current.bio ?? ""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func save() {
        saving = true
        errorMessage = nil
        Task {
            do {
                let trimmedBio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
                let updated = try await auth.updateProfile(ProfileUpdate(
                    displayName: displayName,
                    avatarEmoji: avatarEmoji,
                    avatarColorRaw: avatarColorRaw,
                    bio: .some(trimmedBio.isEmpty ? nil : trimmedBio)
                ))
                user = updated
                displayName = updated.displayName
                onAuthChanged(updated)
                haptics.notify(.success)
                withAnimation(DS.Motion.snappy) { saved = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                    withAnimation { saved = false }
                }
            } catch {
                errorMessage = error.localizedDescription
                haptics.notify(.error)
            }
            saving = false
        }
    }

    private func signOut() {
        Task {
            do {
                try await auth.signOut()
                onAuthChanged(nil)
                haptics.notify(.warning)
                dismiss()
            } catch {
                // Remote logout may fail after the backend has already removed
                // the local session. Reflect the actual signed-out state instead
                // of leaving a stale profile visible.
                if auth.isRemote {
                    onAuthChanged(nil)
                    haptics.notify(.warning)
                    dismiss()
                    return
                }
                errorMessage = error.localizedDescription
                haptics.notify(.error)
            }
        }
    }

    private var signOutMessage: String {
        if auth.isRemote {
            return "This removes the saved session from this device. Your account and cloud data remain. Decks and progress stored here are not affected."
        }
        return "Your profile stays on this device — signing back in brings it back. Decks and progress are not affected."
    }

    private var deleteAccountMessage: String {
        if auth.isRemote {
            return "This permanently deletes your community account and signs you out. Decks and study progress stored on this device are not deleted."
        }
        return "This permanently deletes the offline profile from this device. Decks and study progress are not deleted."
    }

    private func deleteAccount() {
        deletingAccount = true
        errorMessage = nil
        Task {
            do {
                try await auth.deleteAccount()
                onAuthChanged(nil)
                haptics.notify(.warning)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                haptics.notify(.error)
            }
            deletingAccount = false
        }
    }
}
