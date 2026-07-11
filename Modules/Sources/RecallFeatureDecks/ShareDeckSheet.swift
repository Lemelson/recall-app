import SwiftUI
import SwiftData
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSharing
import RecallSocial

/// Лист «Поделиться колодой»: файл .recalldeck (работает всегда, без аккаунтов)
/// и короткий код через community-бэкенд (когда он сконфигурирован).
/// Уже сминченный код показывается сразу — повторный шаринг не плодит
/// дубликаты строк на сервере; новый код персистится в deck.shareCode.
public struct ShareDeckSheet: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialBackend) private var social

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
        .presentationDetents([.height(460)])
        .presentationBackground(.thinMaterial)
        .task {
            exported = DeckSharingService(context: context).export(deck)
            code = deck.shareCode   // существующий код показываем без повторного минтинга
        }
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
                // Честно: строки на сервере insert-only, код отдаёт снимок
                // на момент минтинга, а не текущий состав колоды.
                if let sharedAt = deck.sharedAt {
                    Text("Code shares the deck as of \(sharedAt.formatted(date: .abbreviated, time: .shortened)).")
                        .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
                        .multilineTextAlignment(.center)
                }
                if backend.isConfigured {
                    Button {
                        updateCode()
                    } label: {
                        Label(publishing ? "Updating…" : "Update code", systemImage: "arrow.triangle.2.circlepath")
                            .font(.dsCaption)
                    }
                    .tint(.dsAccent)
                    .disabled(publishing)
                }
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
        publishing = true
        errorMessage = nil
        Task {
            do {
                // Общий с публикацией путь: код минтится один раз и
                // персистится в deck.shareCode/sharedAt.
                let service = DeckPublishingService(context: context, social: social, sharing: backend)
                code = try await service.ensureShareCode(for: deck)
                haptics.notify(.success)
            } catch {
                errorMessage = error.localizedDescription
                haptics.notify(.error)
            }
            publishing = false
        }
    }

    /// «Update code»: НОВЫЙ код для текущего состава колоды (строки на сервере
    /// insert-only). Старый код продолжает отдавать прежний снимок.
    private func updateCode() {
        publishing = true
        errorMessage = nil
        Task {
            do {
                let service = DeckPublishingService(context: context, social: social, sharing: backend)
                code = try await service.refreshShareCode(for: deck)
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
