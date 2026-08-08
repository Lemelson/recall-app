import SwiftUI
import SwiftData
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallFeatureCardEditor

/// Учебная сессия (flip-режим). Tap to reveal → 4 оценки. Свайпы, undo, действия над карточкой.
public struct StudyView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    @State private var model: StudySessionModel?
    @State private var dragOffset: CGSize = .zero
    @State private var flash: Color?
    @State private var editingCard: Card?
    @State private var movingCard: Card?
    @State private var showingCardActions = false
    @State private var typedMode = false
    @State private var typedGuess = ""
    @State private var speechService = SpeechService()
    @FocusState private var typedFocused: Bool
    @AppStorage("hasSeenStudyTutorial") private var hasSeenTutorial = false
    @State private var showTutorial = false
    @Namespace private var glassNS

    public init(deck: Deck) { self.deck = deck }

    public var body: some View {
        ZStack {
            Color.dsBackground.ignoresSafeArea()
            if let flash {
                flash.opacity(0.16).ignoresSafeArea().transition(.opacity)
            }
            if let model {
                if model.finished {
                    StudySummaryView(model: model) { dismiss() }
                } else {
                    session(model)
                }
            } else {
                ProgressView().tint(.dsAccent)
            }

            if showTutorial {
                StudyTutorialOverlay {
                    hasSeenTutorial = true
                    withAnimation(DS.Motion.spring) { showTutorial = false }
                }
                .transition(.opacity)
                .zIndex(1)
            }
        }
        .task {
            if model == nil {
                model = StudySessionModel(deck: deck, context: context, haptics: haptics)
            }
            if !hasSeenTutorial, model?.current != nil {
                withAnimation(DS.Motion.spring) { showTutorial = true }
            }
        }
        .sheet(item: $editingCard) { EditCardView(card: $0) }
        .sheet(item: $movingCard) { MoveCardSheet(card: $0) }
        .sheet(isPresented: $showingCardActions) { cardActionsSheet }
        // Ловим любой выход (крестик, свайп, системный dismiss): корректно закрываем
        // сессию, иначе брошенная сессия навсегда осталась бы с endedAt == nil.
        .onDisappear {
            speechService.stop()
            model?.abandon()
        }
    }

    // MARK: Session

    @ViewBuilder
    private func session(_ model: StudySessionModel) -> some View {
        VStack(spacing: 0) {
            progressBar(model)
            topBar(model)
            if let card = model.current?.card {
                Spacer(minLength: 0)
                cardView(model, card: card)
                    .padding(.horizontal, DS.Spacing.m)
                Spacer(minLength: 0)
                controls(model)
                    .padding(.horizontal, DS.Spacing.m)
                    .padding(.bottom, DS.Spacing.l)
            } else {
                Spacer()
                Text("Nothing due. 🎉").font(.dsSectionTitle).foregroundStyle(Color.dsTextSecondary)
                Spacer()
            }
        }
    }

    /// Тонкий прогресс-бар во всю ширину под статус-баром (как в референсе).
    private func progressBar(_ model: StudySessionModel) -> some View {
        GeometryReader { geo in
            let fraction = model.total > 0 ? Double(model.index) / Double(model.total) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(Color.dsSeparator)
                Capsule().fill(Color.dsLearning)
                    .frame(width: max(0, geo.size.width * fraction))
            }
        }
        .frame(height: 4)
        .animation(DS.Motion.spring, value: model.index)
    }

    private func topBar(_ model: StudySessionModel) -> some View {
        HStack {
            GlassIconButton("xmark", accessibilityLabel: "End session") { dismiss() }

            Spacer()

            Text("\(model.index)/\(model.total)")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(Color.dsTextSecondary)
                .padding(.horizontal, DS.Spacing.m)
                .padding(.vertical, 6)
                .background(Color.dsSurface, in: Capsule())
                .accessibilityLabel("Card \(model.index) of \(model.total)")

            Spacer()

            GlassIconButton("ellipsis", accessibilityLabel: "Card actions") {
                if model.current?.card != nil { showingCardActions = true }
            }
            .disabled(model.current?.card == nil)
        }
        .foregroundStyle(Color.dsTextPrimary)
        .padding(.horizontal, DS.Spacing.m)
        .padding(.top, DS.Spacing.s)
    }

    @ViewBuilder
    private var cardActionsSheet: some View {
        if let card = model?.current?.card {
            CardActionsSheet(
                isFrozen: card.isFrozen,
                onEdit: { editingCard = card },
                onMove: { movingCard = card },
                onToggleFreeze: {
                    let freezing = !card.isFrozen
                    try? CardRepository(context: context).setFrozen(card, freezing)
                    haptics.selection()
                    // Замороженная карточка уходит из очереди сразу, не после перезапуска.
                    if freezing { model?.skipCurrentAndDropSuspended() }
                },
                onReset: {
                    try? CardRepository(context: context).resetProgress(card)
                    model?.skipCurrentAndDropSuspended()
                }
            )
        }
    }

    // MARK: Card

    private func cardView(_ model: StudySessionModel, card: Card) -> some View {
        let blueprint = model.blueprint
        let presentation = StudyCardPresentation(
            blueprint: blueprint,
            values: card.fieldValues,
            direction: model.current?.direction ?? .forward
        )
        return VStack(spacing: DS.Spacing.l) {
            CardFaceContentView(blueprint: blueprint, values: card.fieldValues, face: presentation.promptFace, isPrompt: true)
            if let speech = presentation.promptSpeech {
                pronunciationButton(speech)
            }

            if model.isRevealed {
                if typedMode, !typedGuess.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    typedResultBadge(acceptedAnswers: presentation.acceptedAnswers)
                        .transition(.opacity)
                }
                answerLines
                CardFaceContentView(blueprint: blueprint, values: card.fieldValues, face: presentation.answerFace)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                if let speech = presentation.answerSpeech {
                    pronunciationButton(speech)
                }
            }
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .top)
        .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        .offset(dragOffset)
        .rotationEffect(.degrees(Double(dragOffset.width / 24)))
        .gesture(model.isRevealed ? swipeGesture(model) : nil)
        .onTapGesture { reveal(model) }
        .animation(DS.Motion.reveal, value: model.isRevealed)
    }

    /// Результат печатного ответа: сверяем введённый текст с оборотом карточки.
    /// Сравнение без учёта регистра, пунктуации и лишних пробелов.
    @ViewBuilder
    private func typedResultBadge(acceptedAnswers: [String]) -> some View {
        let correct = TypedAnswerEvaluator.isCorrect(typedGuess, acceptedAnswers: acceptedAnswers)
        HStack(spacing: DS.Spacing.xs) {
            Image(systemName: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
            Text(correct ? "Correct" : "You typed: \(typedGuess.trimmingCharacters(in: .whitespacesAndNewlines))")
                .multilineTextAlignment(.center)
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(correct ? Color.dsSuccess : Color.dsError)
    }

    private func pronunciationButton(_ speech: StudyCardPresentation.Speech) -> some View {
        PronunciationButton(isAvailable: speechService.isAvailable(languageCode: speech.languageCode)) {
            speechService.speak(speech.text, languageCode: speech.languageCode)
            haptics.selection()
        }
    }

    /// Декоративные «строки ответа» — разделитель между вопросом и ответом (как в референсе).
    private var answerLines: some View {
        VStack(spacing: DS.Spacing.s) {
            Capsule().fill(Color.dsSeparator).frame(height: 1.5)
            Capsule().fill(Color.dsSeparator).frame(height: 1.5)
        }
    }

    private func swipeGesture(_ model: StudySessionModel) -> some Gesture {
        DragGesture()
            .onChanged { dragOffset = $0.translation }
            .onEnded { value in
                let dx = value.translation.width
                if dx < -110 { commit(model, .again) }
                else if dx > 110 { commit(model, .good) }
                else { withAnimation(DS.Motion.spring) { dragOffset = .zero } }
            }
    }

    // MARK: Controls

    @ViewBuilder
    private func controls(_ model: StudySessionModel) -> some View {
        if model.isRevealed {
            GlassEffectContainer(spacing: DS.Spacing.s) {
                HStack(spacing: DS.Spacing.s) {
                    ForEach(Rating.allCases) { rating in
                        ratingButton(model, rating)
                            .glassEffectID(rating.rawValue, in: glassNS)
                    }
                }
            }
        } else {
            revealBar(model)
        }
    }

    /// Панель до раскрытия: клавиатура (typed-режим) · «Tap to show answer» · undo.
    private func revealBar(_ model: StudySessionModel) -> some View {
        HStack(spacing: DS.Spacing.m) {
            // Метки .iconOnly: видна иконка, VoiceOver читает текст.
            Button { toggleTypedMode() } label: {
                Label("Type the answer", systemImage: "keyboard")
                    .labelStyle(.iconOnly)
                    .font(.system(.body, weight: .semibold))
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.glass)
            .tint(typedMode ? .dsAccent : .dsTextSecondary)
            .accessibilityAddTraits(typedMode ? .isSelected : [])

            if typedMode {
                TextField("Type your answer", text: $typedGuess)
                    .font(.dsBody)
                    .foregroundStyle(Color.dsTextPrimary)
                    .focused($typedFocused)
                    .submitLabel(.done)
                    .onSubmit { reveal(model) }
                    .padding(.horizontal, DS.Spacing.m)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.dsSurfaceElevated, in: Capsule())
            } else {
                Button { reveal(model) } label: {
                    Text("Tap to show answer")
                        .font(.system(.body, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.dsTextPrimary)
            }

            Button { withAnimation(DS.Motion.snappy) { model.undo() } } label: {
                Label("Undo last answer", systemImage: "arrow.uturn.backward")
                    .labelStyle(.iconOnly)
                    .font(.system(.body, weight: .semibold))
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.glass)
            .tint(.dsTextSecondary)
            .disabled(!model.canUndo)
        }
    }

    private func ratingButton(_ model: StudySessionModel, _ rating: Rating) -> some View {
        let interval = model.intervals[rating] ?? 0
        return Button { commit(model, rating) } label: {
            VStack(spacing: 2) {
                Text(rating.title).font(.system(.subheadline, weight: .semibold))
                if interval > 0 {
                    Text(IntervalFormatter.short(interval))
                        .font(.system(.caption2, weight: .medium))
                        .foregroundStyle(Color.dsTextSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DS.Spacing.s)
        }
        .buttonStyle(.glass)
        .tint(rating.color)
        .accessibilityLabel(interval > 0 ? "\(rating.title), next review in \(IntervalFormatter.short(interval))" : rating.title)
    }

    // MARK: Actions

    private func reveal(_ model: StudySessionModel) {
        typedFocused = false
        withAnimation(DS.Motion.reveal) { model.reveal() }
    }

    private func toggleTypedMode() {
        haptics.selection()
        withAnimation(DS.Motion.snappy) { typedMode.toggle() }
        typedFocused = typedMode
    }

    private func commit(_ model: StudySessionModel, _ rating: Rating) {
        speechService.stop()
        typedGuess = ""
        withAnimation(DS.Motion.snappy) { flash = rating.color }
        withAnimation(DS.Motion.spring) {
            dragOffset = .zero
            model.grade(rating)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation(.easeOut) { flash = nil }
        }
    }
}
