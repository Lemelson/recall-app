import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing

/// Лист «Поделиться колодой»: файл .recalldeck (работает всегда, без аккаунтов)
/// и короткий код через community-бэкенд (когда он сконфигурирован).
public struct ShareDeckSheet: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var exported: SharedDeck?
    @State private var publishing = false
    @State private var code: String?
    @State private var copied = false
    @State private var errorMessage: String?

    private var backend: any SharingBackend { SharingConfiguration.shared.defaultBackend }

    public init(deck: Deck) { self.deck = deck }

    public var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: "Share deck") { dismiss() }
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(deck.name).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                    Text("\(deck.cards.count) cards · progress isn't shared, the recipient starts fresh")
                        .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                }

                if let exported {
                    ShareLink(
                        item: SharedDeckFile(deck: exported),
                        preview: SharePreview(RecallDeckFile.fileName(for: exported))
                    ) {
                        row(
                            title: "Send as a file",
                            subtitle: "AirDrop, Messages, any messenger. Opens in Recall on the other device.",
                            systemImage: "square.and.arrow.up.fill"
                        )
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(TapGesture().onEnded { haptics.impact(.light) })
                }

                codeSection

                if let errorMessage {
                    Text(errorMessage).font(.dsCaption).foregroundStyle(.red)
                }
            }
            .padding(DS.Spacing.m)
            Spacer(minLength: 0)
        }
        .background(Color.dsBackground)
        .presentationDetents([.height(400)])
        .presentationBackground(.thinMaterial)
        .task { exported = DeckSharingService(context: context).export(deck) }
    }

    @ViewBuilder
    private var codeSection: some View {
        if let code {
            VStack(spacing: DS.Spacing.s) {
                Text(code)
                    .font(.system(size: 32, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.dsAccent)
                    .frame(maxWidth: .infinity)
                Button {
                    copyToPasteboard(code)
                    haptics.notify(.success)
                    withAnimation(DS.Motion.snappy) { copied = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                        withAnimation { copied = false }
                    }
                } label: {
                    Label(copied ? "Copied" : "Copy code", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.dsCaption)
                }
                .tint(.dsAccent)
                Text("Anyone can add this deck via Library → Add by code.")
                    .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
                    .multilineTextAlignment(.center)
            }
            .recallCard(fill: .dsSurfaceElevated)
        } else {
            Button {
                publish()
            } label: {
                row(
                    title: publishing ? "Publishing…" : "Get a deck code",
                    subtitle: backend.isConfigured
                        ? "Uploads the deck and gives you a short code to dictate or paste."
                        : "Needs the community backend — not set up in this build (see SUPABASE_SETUP.md). File sharing works right away.",
                    systemImage: "number"
                )
            }
            .buttonStyle(.plain)
            .disabled(publishing || !backend.isConfigured)
            .opacity(backend.isConfigured ? 1 : 0.55)
        }
    }

    private func row(title: String, subtitle: String, systemImage: String) -> some View {
        HStack(spacing: DS.Spacing.m) {
            Image(systemName: systemImage)
                .font(.system(size: 22))
                .frame(width: 32)
                .foregroundStyle(Color.dsAccent)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.dsCardTitle).foregroundStyle(Color.dsTextPrimary)
                Text(subtitle).font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            }
            Spacer(minLength: 0)
        }
        .recallCard(fill: .dsSurfaceElevated)
    }

    private func publish() {
        guard let exported else { return }
        publishing = true
        errorMessage = nil
        Task {
            do {
                let result = try await backend.publish(exported)
                code = result.rawValue
                haptics.notify(.success)
            } catch {
                errorMessage = error.localizedDescription
                haptics.notify(.error)
            }
            publishing = false
        }
    }

    private func copyToPasteboard(_ value: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        #endif
    }
}
