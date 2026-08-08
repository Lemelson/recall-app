import SwiftUI
import SwiftData
import RecallCore
import RecallPersistence
import RecallDesignSystem
import RecallServices
import RecallSocial
import RecallFeatureCardEditor

/// Учебная сессия (flip-режим). Tap to reveal → 4 оценки. Свайпы, undo, действия над карточкой.
public struct StudyView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.socialBackend) private var social
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
    @State private var syncedReviewCount = 0
    @State private var streakSyncError: String?
    @State private var actionError: String?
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
                    withAnimation(reduceMotion ? .easeOut(duration: 0.15) : DS.Motion.spring) {
                        showTutorial = false
                    }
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
                withAnimation(reduceMotion ? .easeOut(duration: 0.15) : DS.Motion.spring) {
                    showTutorial = true
                }
            }
        }
        .task(id: model?.finished) {
            await syncCommunityActivityIfNeeded()
        }
        .sheet(item: $editingCard) { EditCardView(card: $0) }
        .sheet(item: $movingCard) { MoveCardSheet(card: $0) }
        .sheet(isPresented: $showingCardActions) { cardActionsSheet }
        .alert("Study data couldn’t be saved", isPresented: studyErrorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model?.errorMessage ?? "Please try again.")
        }
        .alert("Community streak wasn't updated", isPresented: streakSyncErrorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(streakSyncError ?? "Your reviews are saved on this device.")
        }
        .alert("Couldn’t update the card", isPresented: actionErrorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "Please try again.")
        }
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
                if dynamicTypeSize.isAccessibilitySize {
                    // Keep the answer and grading controls in one scrollable
                    // reading order. Pinning a 2×2 rating grid below the card
                    // leaves too little height for long multilingual answers
                    // at the largest accessibility sizes.
                    ScrollView {
                        VStack(spacing: DS.Spacing.m) {
                            cardView(model, card: card)
                            controls(model)
                        }
                        .padding(.horizontal, DS.Spacing.m)
                        .padding(.vertical, DS.Spacing.m)
                    }
                    .id(model.index)
                    .scrollBounceBehavior(.basedOnSize)
                } else {
                    ScrollView {
                        cardView(model, card: card)
                            .padding(.horizontal, DS.Spacing.m)
                            .padding(.vertical, DS.Spacing.m)
                    }
                    .id(model.index)
                    .scrollBounceBehavior(.basedOnSize)
                    controls(model)
                        .padding(.horizontal, DS.Spacing.m)
                        .padding(.bottom, DS.Spacing.l)
                }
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
        .animation(reduceMotion ? nil : DS.Motion.spring, value: model.index)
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
                    do {
                        try CardRepository(context: context).setFrozen(card, freezing)
                        haptics.selection()
                        // Замороженная карточка уходит из очереди сразу, не после перезапуска.
                        if freezing { model?.skipCurrentAndDropSuspended() }
                    } catch {
                        actionError = "The frozen state was not saved. \(error.localizedDescription)"
                        haptics.notify(.error)
                    }
                },
                onReset: {
                    do {
                        try CardRepository(context: context).resetProgress(card)
                        model?.skipCurrentAndDropSuspended()
                        haptics.selection()
                    } catch {
                        actionError = "The card’s progress was not reset. \(error.localizedDescription)"
                        haptics.notify(.error)
                    }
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
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .move(edge: .bottom))
                    )
                if let speech = presentation.answerSpeech {
                    pronunciationButton(speech)
                }
            }
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .top)
        .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        .offset(dragOffset)
        .rotationEffect(reduceMotion ? .zero : .degrees(Double(dragOffset.width / 24)))
        // At accessibility Dynamic Type sizes the card must remain vertically
        // scrollable. A full-card DragGesture can win the gesture arena even
        // when the movement is vertical, so keep swipe-to-grade as a compact-
        // layout convenience and leave the four explicit buttons available.
        .simultaneousGesture(
            model.isRevealed && !dynamicTypeSize.isAccessibilitySize
                ? swipeGesture(model)
                : nil
        )
        .onTapGesture { reveal(model) }
        .animation(
            reduceMotion ? .easeOut(duration: 0.15) : DS.Motion.reveal,
            value: model.isRevealed
        )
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
            .onChanged { value in
                guard abs(value.translation.width) > abs(value.translation.height) else {
                    dragOffset = .zero
                    return
                }
                dragOffset = value.translation
            }
            .onEnded { value in
                let dx = value.translation.width
                if dx < -110 { commit(model, .again) }
                else if dx > 110 { commit(model, .good) }
                else {
                    withAnimation(reduceMotion ? nil : DS.Motion.spring) {
                        dragOffset = .zero
                    }
                }
            }
    }

    // MARK: Controls

    @ViewBuilder
    private func controls(_ model: StudySessionModel) -> some View {
        if model.isRevealed {
            GlassEffectContainer(spacing: DS.Spacing.s) {
                if dynamicTypeSize.isAccessibilitySize {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: DS.Spacing.s),
                            GridItem(.flexible(), spacing: DS.Spacing.s),
                        ],
                        spacing: DS.Spacing.s
                    ) {
                        ratingButtons(model)
                    }
                } else {
                    HStack(spacing: DS.Spacing.s) {
                        ratingButtons(model)
                    }
                }
            }
        } else {
            revealBar(model)
        }
    }

    @ViewBuilder
    private func ratingButtons(_ model: StudySessionModel) -> some View {
        ForEach(Rating.allCases) { rating in
            ratingButton(model, rating)
                .glassEffectID(rating.rawValue, in: glassNS)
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

            Button {
                withAnimation(reduceMotion ? nil : DS.Motion.snappy) {
                    model.undo()
                }
            } label: {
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
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : DS.Motion.reveal) {
            model.reveal()
        }
    }

    private func toggleTypedMode() {
        haptics.selection()
        withAnimation(reduceMotion ? nil : DS.Motion.snappy) { typedMode.toggle() }
        typedFocused = typedMode
    }

    private func commit(_ model: StudySessionModel, _ rating: Rating) {
        guard model.grade(rating) else {
            // A failed swipe must not leave the card stranded off-screen while
            // the alert asks the learner to try again.
            dragOffset = .zero
            return
        }
        speechService.stop()
        typedGuess = ""
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : DS.Motion.snappy) {
            flash = rating.color
        }
        withAnimation(reduceMotion ? nil : DS.Motion.spring) {
            dragOffset = .zero
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            withAnimation(.easeOut(duration: reduceMotion ? 0.1 : 0.3)) {
                flash = nil
            }
        }
    }

    private var studyErrorPresented: Binding<Bool> {
        Binding(
            get: { model?.errorMessage != nil },
            set: { isPresented in
                if !isPresented { model?.errorMessage = nil }
            }
        )
    }

    private var streakSyncErrorPresented: Binding<Bool> {
        Binding(
            get: { streakSyncError != nil },
            set: { if !$0 { streakSyncError = nil } }
        )
    }

    private var actionErrorPresented: Binding<Bool> {
        Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )
    }

    private func syncCommunityActivityIfNeeded() async {
        guard social.isRemote,
              let model,
              model.finished,
              model.reviewedCount > syncedReviewCount else {
            return
        }
        let delta = model.reviewedCount - syncedReviewCount
        do {
            try await social.recordStudyActivity(on: .now, reviewCount: delta)
            syncedReviewCount = model.reviewedCount
        } catch SocialError.notSignedIn {
            // Community sync is optional for people who use Recall without an
            // account; their reviews remain fully saved on the device.
        } catch {
            streakSyncError = "Your \(model.reviewedCount) reviews are saved on this device, but the community streak could not sync. \(error.localizedDescription)"
        }
    }
}
