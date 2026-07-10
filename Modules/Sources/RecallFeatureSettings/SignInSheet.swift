import SwiftUI
import RecallDesignSystem
import RecallServices
import RecallSocial

/// Вход/регистрация через AuthBackend. Сегодня за протоколом офлайн-бэкенд:
/// любые валидные по форме данные создают профиль на устройстве — и экран
/// говорит об этом прямо; с подключением сервера меняется только бэкенд.
struct SignInSheet: View {
    var onSignedIn: (SocialUser) -> Void
    @Environment(\.authBackend) private var auth
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    private enum Mode: String, CaseIterable, Identifiable {
        case signIn, signUp
        var id: String { rawValue }
        var title: String { self == .signIn ? "Sign in" : "Create account" }
    }

    @State private var mode: Mode = .signUp
    @State private var email = ""
    @State private var password = ""
    @State private var loading = false
    @State private var errorMessage: String?

    private var emailValid: Bool { CredentialsValidator.isValidEmail(email) }
    private var passwordValid: Bool { CredentialsValidator.isValidPassword(password) }
    private var formValid: Bool { emailValid && passwordValid }

    var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: mode.title) { dismiss() }
            ScrollView {
                VStack(spacing: DS.Spacing.m) {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    VStack(spacing: DS.Spacing.s) {
                        field {
                            TextField("Email", text: $email)
                                .textContentType(.emailAddress)
                                .autocorrectionDisabled()
                            #if os(iOS)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                            #endif
                        }
                        if !email.isEmpty && !emailValid {
                            hint("Enter a valid email address, like name@example.com.")
                        }
                        field {
                            SecureField("Password (min \(CredentialsValidator.minimumPasswordLength) characters)", text: $password)
                                .textContentType(mode == .signUp ? .newPassword : .password)
                        }
                        if !password.isEmpty && !passwordValid {
                            hint("Password needs at least \(CredentialsValidator.minimumPasswordLength) characters.")
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.dsCaption).foregroundStyle(Color.dsError)
                            .multilineTextAlignment(.center)
                    }

                    PrimaryActionButton(
                        loading ? "One moment…" : mode.title,
                        systemImage: "person.crop.circle.badge.checkmark"
                    ) { submit() }
                    .disabled(loading || !formValid)
                    .opacity(formValid ? 1 : 0.5)

                    if !auth.isRemote {
                        // Честная подпись: аккаунт не облачный, пароль не хранится.
                        Label(
                            "Offline profile — stored on this device. Your password isn't stored anywhere. Cloud accounts arrive with the community server.",
                            systemImage: "iphone"
                        )
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextTertiary)
                    }
                }
                .padding(DS.Spacing.m)
            }
        }
        .background(Color.dsBackground)
        .presentationDetents([.height(420), .large])
        .presentationBackground(.thinMaterial)
    }

    private func field(@ViewBuilder content: () -> some View) -> some View {
        content()
            .font(.dsBody)
            .foregroundStyle(Color.dsTextPrimary)
            .padding(DS.Spacing.m)
            .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous))
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.dsCaption)
            .foregroundStyle(Color.dsTextSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func submit() {
        loading = true
        errorMessage = nil
        Task {
            do {
                let user: SocialUser
                switch mode {
                case .signIn: user = try await auth.signIn(email: email, password: password)
                case .signUp: user = try await auth.signUp(email: email, password: password)
                }
                haptics.notify(.success)
                dismiss()
                onSignedIn(user)
            } catch {
                errorMessage = error.localizedDescription
                haptics.notify(.error)
            }
            loading = false
        }
    }
}
