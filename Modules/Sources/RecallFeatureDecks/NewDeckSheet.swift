import SwiftUI
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices

/// Модалка создания колоды — нижний лист в духе референса:
/// центрированный заголовок + закрытие, подзаголовок, крупное поле имени и
/// акцентная стеклянная кнопка. Алгоритм/шаблон спрятаны в «Advanced options»,
/// чтобы базовый сценарий оставался однокнопочным, а расширяемость не терялась.
public struct NewDeckSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var schedulerType: SchedulerIdentifier = .sm2
    @State private var noteTypeID: NoteTypeIdentifier = .basic
    @State private var showingAdvanced = false
    @State private var creationError: String?
    @FocusState private var nameFocused: Bool

    var onCreated: (Deck) -> Void

    public init(onCreated: @escaping (Deck) -> Void) {
        self.onCreated = onCreated
    }

    /// Пресеты из каталога (единый источник имён с LearningAlgorithmPickerView);
    /// заблокированные (премиум/нереализованные) в создание колоды не попадают.
    private var presets: [LearningAlgorithmPreset] { LearningAlgorithmCatalog.all.filter { !$0.isLocked } }
    private var noteTypes: [NoteTypeBlueprint] { NoteTypeRegistry.shared.all }
    private var canCreate: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    private var selectedPreset: LearningAlgorithmPreset? {
        LearningAlgorithmCatalog.preset(for: schedulerType)
    }

    public var body: some View {
        VStack(spacing: 0) {
            SheetHandleHeader(title: "New deck") { dismiss() }

            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.l) {
                    captionedTitle

                    TextField("Deck name", text: $name)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(Color.dsTextPrimary)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit { if canCreate { create() } }
                        .padding(DS.Spacing.m)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .background(Color.dsSurfaceElevated, in: RoundedRectangle(cornerRadius: DS.Radius.control, style: .continuous))

                    createButton

                    if let creationError {
                        Label(creationError, systemImage: "exclamationmark.triangle")
                            .font(.dsCaption)
                            .foregroundStyle(Color.dsError)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    advancedSection
                }
                .padding(DS.Spacing.m)
            }
        }
        .background(Color.dsBackground)
        .presentationDetents([.height(showingAdvanced ? 560 : 360), .large])
        .presentationDragIndicator(.hidden)
        .presentationBackground(.thinMaterial)
        .onAppear { nameFocused = true }
    }

    private var captionedTitle: some View {
        Text("\(Text("Create your own deck. ").foregroundStyle(Color.dsTextPrimary))\(Text("You get the best results from the cards you create yourself.").foregroundStyle(Color.dsTextSecondary))")
        .font(.system(.callout, weight: .medium))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var createButton: some View {
        Button(action: create) {
            Text("Create new deck")
                .font(.system(size: 18, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Spacing.m)
        }
        .buttonStyle(.glassProminent)
        .tint(.dsAccent)
        .disabled(!canCreate)
        .opacity(canCreate ? 1 : 0.5)
    }

    private var advancedSection: some View {
        DisclosureGroup(isExpanded: $showingAdvanced.animation(DS.Motion.snappy)) {
            VStack(alignment: .leading, spacing: DS.Spacing.m) {
                field(title: "Learning algorithm") {
                    Picker("Algorithm", selection: $schedulerType) {
                        ForEach(presets) { Text($0.title).tag($0.id) }
                    }
                    .pickerStyle(.menu)
                    .tint(.dsAccent)
                }
                // Рекомендация пресета видна ДО создания — лимит не меняется втихую.
                if let recommended = selectedPreset?.recommendedNewCardsPerDay {
                    Label(LearningAlgorithmPreset.recommendedLimitText(recommended), systemImage: "calendar.badge.clock")
                        .font(.dsCaption)
                        .foregroundStyle(Color.dsTextSecondary)
                }
                field(title: "Card template") {
                    Picker("Template", selection: $noteTypeID) {
                        ForEach(noteTypes) { Text($0.name).tag($0.id) }
                    }
                    .pickerStyle(.menu)
                    .tint(.dsAccent)
                }
            }
            .padding(.top, DS.Spacing.s)
        } label: {
            Label("Advanced options", systemImage: "slider.horizontal.3")
                .font(.dsCaption)
                .foregroundStyle(Color.dsTextSecondary)
        }
        .tint(.dsTextSecondary)
    }

    private func field<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title).font(.dsBody).foregroundStyle(Color.dsTextPrimary)
            Spacer()
            content()
        }
    }

    private func create() {
        guard canCreate else { return }
        creationError = nil
        do {
            let repo = DeckRepository(context: context)
            let deck = try repo.createDeck(
                name: name,
                schedulerType: schedulerType,
                noteTypeID: noteTypeID,
                newCardsPerDayLimit: selectedPreset?.recommendedNewCardsPerDay ?? 20
            )
            haptics.notify(.success)
            dismiss()
            onCreated(deck)
        } catch {
            haptics.notify(.error)
            creationError = "The deck wasn’t created. \(error.localizedDescription)"
        }
    }
}
