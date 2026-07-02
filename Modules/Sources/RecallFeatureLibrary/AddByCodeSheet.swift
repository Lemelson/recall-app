import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing

/// Лист «Add by code»: получить колоду друга по 8-символьному коду.
struct AddByCodeSheet: View {
    var onInstalled: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var input = ""
    @State private var loading = false
    @State private var errorMessage: String?

    private var backend: any SharingBackend { SharingConfiguration.shared.defaultBackend }
    private var code: ShareCode { ShareCode(userInput: input) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: "Add by code") { dismiss() }
            VStack(spacing: DS.Spacing.m) {
                TextField("8-character deck code", text: $input)
                    .font(.system(size: 24, weight: .semibold, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .autocorrectionDisabled()
                #if os(iOS)
                    .textInputAutocapitalization(.characters)
                #endif
                    .padding(DS.Spacing.m)
                    .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous))
                    .foregroundStyle(Color.dsTextPrimary)

                if !backend.isConfigured {
                    Text("Deck codes need the community backend, which isn't set up in this build. Ask your friend to send the deck as a file instead — that always works.")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextSecondary)
                        .multilineTextAlignment(.center)
                }

                if let errorMessage {
                    Text(errorMessage).font(.dsCaption).foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }

                PrimaryActionButton(loading ? "Loading…" : "Get deck", systemImage: "arrow.down.circle.fill") {
                    fetch()
                }
                .disabled(loading || !code.isPlausible || !backend.isConfigured)
                .opacity(code.isPlausible && backend.isConfigured ? 1 : 0.5)
            }
            .padding(DS.Spacing.m)
            Spacer(minLength: 0)
        }
        .background(Color.dsBackground)
        .presentationDetents([.height(320)])
        .presentationBackground(.thinMaterial)
    }

    private func fetch() {
        loading = true
        errorMessage = nil
        Task {
            do {
                let shared = try await backend.fetch(code)
                let deck = try DeckSharingService(context: context).install(shared)
                haptics.notify(.success)
                dismiss()
                onInstalled(deck.name)
            } catch {
                errorMessage = error.localizedDescription
                haptics.notify(.error)
            }
            loading = false
        }
    }
}
