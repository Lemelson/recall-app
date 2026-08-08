import SwiftUI
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices

/// Настройки колоды: дневные лимиты, архив и параметры алгоритма (по схеме).
/// Лимиты и архив пишутся сразу (простые значения, откатывать нечего);
/// настройки алгоритма сохраняются кнопкой после валидации в AlgorithmConfigForm.
public struct DeckOptionsSheet: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var newCardsLimit: Int
    @State private var reviewsLimit: Int
    @State private var isArchived: Bool
    @State private var errorMessage: String?

    public init(deck: Deck) {
        self.deck = deck
        _newCardsLimit = State(initialValue: deck.newCardsPerDayLimit)
        _reviewsLimit = State(initialValue: deck.reviewsPerDayLimit)
        _isArchived = State(initialValue: deck.isArchived)
    }

    private var scheduler: any Scheduler {
        SchedulerRegistry.shared.schedulerOrDefault(for: deck.schedulerType)
    }

    private var algorithmTitle: String {
        LearningAlgorithmCatalog.preset(for: deck.schedulerType)?.title ?? scheduler.displayName
    }

    public var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: "Deck options") { dismiss() }

            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    limitsSection
                    archiveSection
                    algorithmSection
                }
                .padding(DS.Spacing.m)
                .padding(.bottom, DS.Spacing.xl)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Color.dsBackground)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(.thinMaterial)
        .alert("Couldn’t save deck options", isPresented: errorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
        // Зажим — в состоянии, а не только при записи: набранное «-5» не должно
        // оставаться на экране, пока модель молча хранит 0 (экран != персист).
        // Присвоение зажатого значения повторно вызывает onChange, который и сохранит.
        .onChange(of: newCardsLimit) { _, value in
            if value < 0 { newCardsLimit = 0; return }
            persistLimits()
        }
        .onChange(of: reviewsLimit) { _, value in
            if value < 0 { reviewsLimit = 0; return }
            persistLimits()
        }
        .onChange(of: isArchived) { persistArchived() }
    }

    // MARK: Дневные лимиты

    private var limitsSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            SectionHeader("Daily limits")
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                limitRow(
                    title: "New cards per day",
                    value: $newCardsLimit,
                    caption: "How many unseen cards enter study each day. 0 stops introducing new cards."
                )
                Divider().overlay(Color.dsSeparator)
                limitRow(
                    title: "Reviews per day",
                    value: $reviewsLimit,
                    caption: "Cap on due reviews per day. 0 means no limit."
                )
            }
            .recallCard(padding: DS.Spacing.m)
        }
    }

    private func limitRow(title: String, value: Binding<Int>, caption: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            HStack(spacing: DS.Spacing.s) {
                Text(title)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextPrimary)
                Spacer(minLength: DS.Spacing.s)
                TextField("", value: value, format: .number)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextPrimary)
                    .multilineTextAlignment(.trailing)
                    .numericKeyboard()
                    .frame(width: 64)
                    .padding(.vertical, 6)
                    .padding(.horizontal, DS.Spacing.xs)
                    .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                Stepper("", value: value, in: 0...9_999)
                    .labelsHidden()
            }
            Text(caption)
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Архив

    private var archiveSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            SectionHeader("Archive")
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Toggle(isOn: $isArchived) {
                    HStack(spacing: DS.Spacing.s) {
                        Image(systemName: "archivebox")
                            .foregroundStyle(Color.dsTextSecondary)
                        Text("Archive this deck")
                            .font(.dsBody)
                            .foregroundStyle(Color.dsTextPrimary)
                    }
                }
                .tint(.dsAccent)
                Text("Archived decks move out of Home and are excluded from study and forecasts. Progress is kept.")
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsTextTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .recallCard(padding: DS.Spacing.m)
        }
    }

    // MARK: Настройки алгоритма

    private var algorithmSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            SectionHeader("Algorithm settings") {
                Text(algorithmTitle)
                    .font(.dsCaption)
                    .foregroundStyle(Color.dsAccent)
            }
            AlgorithmConfigForm(scheduler: scheduler, config: deck.schedulerConfig) { config in
                deck.schedulerConfig = config
                deck.updatedAt = .now
                do {
                    try context.save()
                    haptics.notify(.success)
                } catch {
                    context.rollback()
                    errorMessage = "The algorithm settings were not saved. \(error.localizedDescription)"
                    haptics.notify(.error)
                }
            }
            .recallCard(padding: DS.Spacing.m)
        }
    }

    // MARK: Запись

    private func persistLimits() {
        // Состояние уже зажато в onChange (экран == персист); max(0,) остаётся
        // страховкой от транзиентно-отрицательного соседнего поля.
        deck.newCardsPerDayLimit = max(0, newCardsLimit)
        deck.reviewsPerDayLimit = max(0, reviewsLimit)
        deck.updatedAt = .now
        do {
            try context.save()
        } catch {
            context.rollback()
            newCardsLimit = deck.newCardsPerDayLimit
            reviewsLimit = deck.reviewsPerDayLimit
            errorMessage = "The daily limits were not saved. \(error.localizedDescription)"
            haptics.notify(.error)
        }
    }

    private func persistArchived() {
        do {
            try DeckRepository(context: context).setArchived(deck, isArchived)
            haptics.selection()
        } catch {
            isArchived = deck.isArchived
            errorMessage = "The archive setting was not saved. \(error.localizedDescription)"
            haptics.notify(.error)
        }
    }

    private var errorPresented: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }
}
