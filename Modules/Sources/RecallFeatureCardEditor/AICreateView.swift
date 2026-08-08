import SwiftUI
import os
import RecallCore
import RecallPersistence
import RecallAI
import RecallDesignSystem
import RecallServices

/// «Create with AI» — генерация карточек DeepSeek из описания или вставленного текста,
/// с диктовкой через Whisper и перепроверкой дублей. Ключ берётся из AIConfiguration.
public struct AICreateView: View {
    let deck: Deck
    @Environment(\.modelContext) private var context
    @Environment(\.haptics) private var haptics
    @Environment(\.dismiss) private var dismiss

    enum Mode: String, CaseIterable, Identifiable {
        case describe, paste
        var id: String { rawValue }
        var title: String { self == .describe ? "Describe" : "Paste text" }
    }

    @State private var mode: Mode = .describe
    @State private var instruction = ""
    @State private var pasteText = ""
    @State private var blocks: [String] = []
    @State private var count = 20
    @State private var reverseCards: Bool

    @State private var isGenerating = false
    @State private var generationStartedAt: Date?
    @State private var generationID: UUID?
    @State private var genTask: Task<Void, Never>?
    @State private var errorMessage: String?

    @State private var generated: [GeneratedCard] = []
    @State private var pendingMatches: [DuplicateMatch] = []
    @State private var showingReview = false

    @State private var recorder = AIDictationRecorder()
    @State private var isTranscribing = false
    /// Режим, в котором началась запись: транскрипт вернётся в его поле,
    /// даже если пользователь успел переключить сегмент.
    @State private var dictationMode: Mode?
    @FocusState private var focused: Bool

    /// `initialText` (напр. текст из PDF) сразу открывает режим «Paste text»
    /// с готовым блоком — остаётся только нажать Generate.
    public init(deck: Deck, initialText: String? = nil) {
        self.deck = deck
        _reverseCards = State(
            initialValue: deck.noteType.supportsReverse && deck.noteType.id != .basic
        )
        if let initialText, !initialText.isEmpty {
            _mode = State(initialValue: .paste)
            _blocks = State(initialValue: [initialText])
        }
    }

    /// Сбой записи расхода не должен блокировать карточки — но и молчать нельзя.
    private static let log = Logger(subsystem: "com.recall.app", category: "ai-create")

    private var aiEnabled: Bool { AIConfiguration.shared.isEnabled }

    public var body: some View {
        NavigationStack {
            Group {
                if aiEnabled { content } else { notConfigured }
            }
            .recallScreenBackground()
            .inlineNavTitle("Create with AI")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .sheet(isPresented: $showingReview) {
                DuplicateReviewView(
                    matches: pendingMatches,
                    onFinish: { dropped in
                        save(generated.filter { !dropped.contains($0.id) })
                    },
                    onCancel: cancelDuplicateReview
                )
            }
        }
    }

    // MARK: Content

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.l) {
                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                // Пока идёт запись, целевое поле зафиксировано — смена режима запутала бы.
                .disabled(recorder.phase == .recording)

                if mode == .describe { describeBlock } else { pasteBlock }

                countStepper
                if deck.noteType.supportsReverse {
                    Toggle("Create reverse cards too", isOn: $reverseCards)
                        .font(.dsBody)
                        .tint(.dsAccent)
                        .accessibilityHint("Studies each card in both directions.")
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.dsCaption).foregroundStyle(.orange)
                }
                generateButton
                Text(
                    usesPersonalKey
                        ? "Requests use your OpenRouter account; Recall only tracks usage on this device."
                        : "\(remainingGenerations) AI generations left this week"
                )
                    .font(.dsCaption).foregroundStyle(Color.dsTextTertiary)
                    .frame(maxWidth: .infinity)
            }
            .padding(DS.Spacing.m)
        }
        .scrollDismissesKeyboard(.interactively)
        .overlay { if isGenerating { generatingOverlay } }
    }

    private var describeBlock: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text("Tell the AI what to make")
                .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            editor(text: $instruction,
                   placeholder: "e.g. I'm learning Serbian (native Russian). Make basic travel phrases with pronunciation.")
            micRow
        }
    }

    private var pasteBlock: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.s) {
            if !blocks.isEmpty {
                ForEach(Array(blocks.enumerated()), id: \.offset) { idx, block in
                    HStack(spacing: DS.Spacing.s) {
                        Image(systemName: "doc.text").foregroundStyle(Color.dsAccent)
                        Text(block).font(.dsCaption).foregroundStyle(Color.dsTextSecondary).lineLimit(2)
                        Spacer()
                        Button { blocks.remove(at: idx) } label: {
                            Label("Remove text block", systemImage: "xmark.circle.fill")
                                .labelStyle(.iconOnly)
                                .foregroundStyle(Color.dsTextTertiary)
                        }
                    }
                    .padding(DS.Spacing.s)
                    .background(Color.dsSurface, in: RoundedRectangle(cornerRadius: DS.Radius.small, style: .continuous))
                }
            }
            Text("Paste source text (you can add several)")
                .font(.dsCaption).foregroundStyle(Color.dsTextSecondary)
            editor(text: $pasteText, placeholder: "Paste notes, an article, a word list…")
            micRow
            Button {
                let t = pasteText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty else { return }
                blocks.append(t); pasteText = ""; haptics.selection()
            } label: {
                Label("Add block", systemImage: "plus").font(.dsBody)
            }
            .buttonStyle(.glass).tint(.dsAccent)
            .disabled(pasteText.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    private func editor(text: Binding<String>, placeholder: String) -> some View {
        ZStack(alignment: .topLeading) {
            if text.wrappedValue.isEmpty {
                Text(placeholder)
                    .font(.dsBody).foregroundStyle(Color.dsTextTertiary)
                    .padding(.horizontal, DS.Spacing.m + 4).padding(.vertical, DS.Spacing.m + 6)
                    .allowsHitTesting(false)
            }
            TextEditor(text: text)
                .font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 120)
                .focused($focused)
                .padding(DS.Spacing.xs)
        }
        .recallCard(fill: .dsSurfaceElevated, cornerRadius: DS.Radius.control)
    }

    // MARK: Mic

    private var micRow: some View {
        HStack(spacing: DS.Spacing.s) {
            Button { toggleDictation() } label: {
                HStack(spacing: DS.Spacing.xs) {
                    Image(systemName: recorder.phase == .recording ? "stop.circle.fill" : "mic.fill")
                    Text(micLabel).font(.dsCaption)
                }
                .padding(.horizontal, DS.Spacing.m).padding(.vertical, DS.Spacing.s)
            }
            .buttonStyle(.glass)
            .tint(recorder.phase == .recording ? .red : .dsAccent)
            .disabled(isTranscribing)

            if recorder.phase == .recording {
                Text(timeString(recorder.elapsed)).font(.dsCaption.monospacedDigit())
                    .foregroundStyle(Color.dsTextSecondary)
            } else if isTranscribing {
                ProgressView().controlSize(.small)
            }
            Spacer()
            Text(
                usesPersonalKey
                    ? "Up to 5 min per recording"
                    : "\(Int(remainingWeekly / 60)) min left this week"
            )
                .font(.system(size: 11)).foregroundStyle(Color.dsTextTertiary)
        }
    }

    private var micLabel: String {
        if recorder.phase == .recording { return "Stop" }
        if isTranscribing { return "Transcribing…" }
        return "Dictate"
    }

    // MARK: Count + Generate

    private var countStepper: some View {
        Stepper(value: $count, in: 5...100, step: 5) {
            HStack {
                Text("Cards to generate").font(.dsBody).foregroundStyle(Color.dsTextPrimary)
                Spacer()
                Text("\(count)").font(.dsStatNumber).foregroundStyle(Color.dsAccent)
            }
        }
        .tint(.dsAccent)
    }

    private var generateButton: some View {
        Button(action: generate) {
            Label("Generate with AI", systemImage: "sparkles")
                .font(.system(size: 18, weight: .semibold))
                .frame(maxWidth: .infinity).padding(.vertical, DS.Spacing.m)
                .foregroundStyle(.white)
                .background(
                    LinearGradient(colors: [Color(red: 0.55, green: 0.30, blue: 0.95),
                                            Color(red: 0.85, green: 0.25, blue: 0.60),
                                            Color(red: 0.98, green: 0.55, blue: 0.25)],
                                   startPoint: .leading, endPoint: .trailing),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
        .opacity(canGenerate ? 1 : 0.5)
        .disabled(!canGenerate)
    }

    private var generatingOverlay: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: DS.Spacing.m) {
                ProgressView().controlSize(.large).tint(.white)
                if let generationStartedAt {
                    TimelineView(.periodic(from: .now, by: 1)) { timeline in
                        let elapsed = max(0, timeline.date.timeIntervalSince(generationStartedAt))
                        VStack(spacing: DS.Spacing.xs) {
                            Text(
                                elapsed < 30
                                    ? "DeepSeek is writing your cards…"
                                    : "DeepSeek is still reasoning on a privacy-preserving endpoint…"
                            )
                            .font(.dsBody)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            Text("\(timeString(elapsed)) elapsed · you can cancel safely")
                                .font(.dsCaption.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.72))
                        }
                    }
                }
                Button("Cancel", action: cancelGeneration)
                    .font(.dsBody.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.top, DS.Spacing.xs)
            }
            .padding(DS.Spacing.xl)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous))
        }
    }

    private var notConfigured: some View {
        VStack(spacing: DS.Spacing.m) {
            Image(systemName: "sparkles").font(.system(size: 40)).foregroundStyle(Color.dsTextTertiary)
            Text("AI isn’t set up").font(.dsSectionTitle).foregroundStyle(Color.dsTextPrimary)
            Text("AI card generation and dictation need an OpenRouter API key. Add yours in Settings → AI — it takes a minute.")
                .font(.dsBody).foregroundStyle(Color.dsTextSecondary).multilineTextAlignment(.center)
        }
        .padding(DS.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Logic

    private var canGenerate: Bool {
        guard !isGenerating else { return false }
        switch mode {
        case .describe: return !instruction.trimmingCharacters(in: .whitespaces).isEmpty
        case .paste: return !blocks.isEmpty || !pasteText.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    private var usesPersonalKey: Bool {
        AIConfiguration.shared.personalKey != nil
    }

    private func generate() {
        focused = false
        errorMessage = nil
        // Лимит проверяем ДО запуска: не тратим запрос, который не засчитаем.
        guard usesPersonalKey || AIUsageStore(context: context).canGenerate() else {
            errorMessage = "Weekly AI generation limit reached (\(AIUsageStore.weeklyGenerationLimit) per week). It resets at the start of next week."
            haptics.notify(.warning)
            return
        }
        isGenerating = true
        generationStartedAt = .now
        let requestID = UUID()
        generationID = requestID
        let request = buildRequest()
        genTask = Task {
            do {
                let result = try await CardGenerationService().generate(request)
                if Task.isCancelled { return }
                recordUsage { try $0.recordGeneration(tokens: result.usage.totalTokens) }
                handleGenerated(result.cards)
            } catch is CancellationError {
                // Пользователь отменил — молча выходим.
            } catch {
                if !Task.isCancelled {
                    errorMessage = (error as? AIError)?.errorDescription ?? error.localizedDescription
                    haptics.notify(.error)
                }
            }
            if generationID == requestID {
                isGenerating = false
                generationStartedAt = nil
                generationID = nil
            }
        }
    }

    private func cancelGeneration() {
        genTask?.cancel()
        genTask = nil
        generationID = nil
        isGenerating = false
        generationStartedAt = nil
        haptics.selection()
    }

    private func buildRequest() -> CardGenerationRequest {
        let promptKeys = deck.noteType.front.fieldKeys
        let existing = deck.cards.compactMap { card -> String? in
            let prompt = promptKeys.compactMap { key -> String? in
                let value = card.fieldValues[key]?.text
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return value.isEmpty ? nil : value
            }.joined(separator: " / ")
            return prompt.isEmpty ? nil : prompt
        }

        let mode: CardGenerationRequest.Mode
        switch self.mode {
        case .describe:
            mode = .prompt(instruction)
        case .paste:
            let all = (blocks + [pasteText]).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            mode = .sourceText(all.joined(separator: "\n\n"))
        }
        return CardGenerationRequest(
            mode: mode,
            desiredCount: count,
            fields: deck.noteType.fields,
            existingPrompts: existing
        )
    }

    private func handleGenerated(_ cards: [GeneratedCard]) {
        generated = cards
        let promptKeys = deck.noteType.front.fieldKeys
        let answerKeys = deck.noteType.back.fieldKeys
        let candidates = cards.map { generated in
            CardText(
                id: generated.id,
                prompts: promptKeys.compactMap { generated.fields[$0] },
                answers: answerKeys.compactMap { generated.fields[$0] }
            )
        }
        let existing = deck.cards.map { card in
            CardText(
                id: card.id,
                prompts: promptKeys.compactMap { card.fieldValues[$0]?.text },
                answers: answerKeys.compactMap { card.fieldValues[$0]?.text }
            )
        }
        let matches = DuplicateDetector.findDuplicates(candidates: candidates, existing: existing)
        if matches.isEmpty {
            save(cards)
        } else {
            pendingMatches = matches
            showingReview = true
        }
    }

    private func save(_ cards: [GeneratedCard]) {
        guard !cards.isEmpty else { dismiss(); return }
        let rows: [CardFieldValues] = cards.map { gen in
            gen.fields.reduce(into: CardFieldValues()) { result, pair in
                result[pair.key] = .text(pair.value)
            }
        }
        do {
            let added = try CardRepository(context: context).addCards(
                to: deck,
                rows: rows,
                reverse: reverseCards
            )
            guard added > 0 else {
                errorMessage = "All generated cards already exist in this deck."
                haptics.notify(.warning)
                return
            }
            haptics.notify(.success)
            dismiss()
        } catch {
            haptics.notify(.error)
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "Couldn't save the cards."
        }
    }

    private func cancelDuplicateReview() {
        generated = []
        pendingMatches = []
        showingReview = false
        haptics.selection()
    }

    private var remainingGenerations: Int {
        AIUsageStore(context: context).remainingGenerations()
    }

    /// Запись расхода: сбой не блокирует результат для пользователя, но логируется.
    private func recordUsage(_ record: (AIUsageStore) throws -> Void) {
        do { try record(AIUsageStore(context: context)) }
        catch { Self.log.error("AI usage recording failed: \(String(describing: error))") }
    }

    // MARK: Dictation

    private var remainingWeekly: Double {
        AIUsageStore(context: context).remainingTranscriptionSeconds()
    }

    private func toggleDictation() {
        if recorder.phase == .recording {
            finishDictation()
        } else {
            startDictation()
        }
    }

    private func startDictation() {
        let store = AIUsageStore(context: context)
        guard usesPersonalKey || store.canTranscribe() else {
            errorMessage = "The weekly dictation allowance is used up. Add a personal OpenRouter key in Settings to continue."
            return
        }
        let cap = usesPersonalKey
            ? AIUsageStore.singleRecordingLimit
            : min(AIUsageStore.singleRecordingLimit, store.remainingTranscriptionSeconds())
        // Целевое поле фиксируем в момент нажатия — не в момент доставки текста.
        let targetMode = mode
        Task {
            guard await recorder.requestPermission() else {
                errorMessage = "Microphone access is needed to dictate."
                return
            }
            do {
                try recorder.start(maxDuration: cap) {
                    finishDictation()   // авто-стоп по лимиту
                }
                dictationMode = targetMode
                haptics.impact(.medium)
            } catch {
                errorMessage = "Couldn't start recording."
            }
        }
    }

    /// Поле, куда вернётся транскрипт указанного режима.
    private func dictationBinding(for mode: Mode) -> Binding<String> {
        mode == .describe ? $instruction : $pasteText
    }

    private func finishDictation() {
        let target = dictationBinding(for: dictationMode ?? mode)
        dictationMode = nil
        guard let capture = recorder.stop() else { return }
        haptics.impact(.light)
        isTranscribing = true
        Task {
            do {
                let result = try await OpenRouterClient().transcribe(audio: capture.data, format: capture.format)
                recordUsage { try $0.recordTranscription(seconds: max(capture.duration, result.usage.seconds)) }
                let trimmed = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    let existing = target.wrappedValue
                    target.wrappedValue = existing.isEmpty ? trimmed : existing + " " + trimmed
                }
            } catch {
                errorMessage = (error as? AIError)?.errorDescription ?? "Transcription failed."
            }
            isTranscribing = false
        }
    }

    private func timeString(_ t: TimeInterval) -> String {
        String(format: "%d:%02d", Int(t) / 60, Int(t) % 60)
    }
}
