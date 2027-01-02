import SwiftUI
import VerbKit
import WidgetKit

/// A round of kanji practice to run; put it in `kanjiPracticeCover(_:)`.
struct KanjiPracticeRound: Equatable {
    enum Kind {
        /// Shows each kanji first, then asks about it and starts its reviews.
        case learn
        /// The kanji that are due; the answers decide when they come back.
        case review
        /// The missed ones once more; changes nothing.
        case again
    }

    let kind: Kind
    let entries: [KanjiEntry]
}

extension View {
    /// Runs kanji practice over the page while `round` is set. A link that arrives asks before leaving it.
    func kanjiPracticeCover(_ round: Binding<KanjiPracticeRound?>) -> some View {
        modifier(KanjiPracticeCover(round: round))
    }
}

private struct KanjiPracticeCover: ViewModifier {
    @Binding var round: KanjiPracticeRound?
    @Environment(SheetQuiz.self) private var sheetQuiz: SheetQuiz?
    /// What to open once the cover has closed.
    @State private var linkAfter: URL?

    func body(content: Content) -> some View {
        content
            .quizCover($round, onDismiss: openLink) { round in
                KanjiPracticeView(round: round) { self.round = nil }
                    .leaveQuizAlert(link: Binding(
                        get: { sheetQuiz?.waitingLink }, set: { sheetQuiz?.waitingLink = $0 }
                    )) { url in
                        linkAfter = url
                        self.round = nil
                    }
                    .onDisappear { sheetQuiz?.isRunning = false }
            }
            .onChange(of: round != nil) { _, isRunning in sheetQuiz?.isRunning = isRunning }
    }

    private func openLink() {
        guard let link = linkAfter else { return }
        linkAfter = nil
        sheetQuiz?.linkToOpen = link
    }
}

/// Kanji practice: new kanji are shown first, then each one's meaning and reading are typed, then the results.
private struct KanjiPracticeView: View {
    let onDone: () -> Void

    @Environment(KanjiStore.self) private var store: KanjiStore?
    @Environment(ReviewStore.self) private var reviews
    @Environment(QuizHistoryStore.self) private var quizHistory
    @State private var round: KanjiPracticeRound
    /// The new kanji on show; nil once they have all been seen.
    @State private var introIndex: Int?
    @State private var model: KanjiPracticeModel?
    @State private var confirmingQuit = false

    init(round: KanjiPracticeRound, onDone: @escaping () -> Void) {
        _round = State(initialValue: round)
        _introIndex = State(initialValue: round.kind == .learn && !round.entries.isEmpty ? 0 : nil)
        self.onDone = onDone
    }

    var body: some View {
        // Not a `Group`, whose `onAppear` would run for each branch.
        ZStack {
            if let introIndex {
                KanjiIntroPage(entry: round.entries[introIndex], index: introIndex, count: round.entries.count,
                               onQuit: onDone) {
                    self.introIndex = introIndex + 1 < round.entries.count ? introIndex + 1 : nil
                }
            } else if let model {
                if model.isFinished {
                    KanjiPracticeResults(kind: round.kind, model: model, onDone: onDone) { missed in
                        let again = KanjiPracticeRound(kind: .again, entries: missed)
                        round = again
                        self.model = makeModel(again)
                    }
                } else {
                    KanjiQuestionPage(model: model) { confirmingQuit = true }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .paperBackground()
        .onAppear { if model == nil { model = makeModel(round) } }
        .onDisappear {
            model?.commit()
            // The widgets read quiz history, which these answers add to.
            WidgetCenter.shared.reloadAllTimelines()
        }
        .quizQuitDialog(isPresented: $confirmingQuit, onQuit: onDone)
    }

    private func makeModel(_ round: KanjiPracticeRound) -> KanjiPracticeModel {
        let entries = store?.searchIndex?.entries ?? round.entries
        let practised = Set(reviews.cards(in: .kanji).map(\.id.subject))
        let kind = round.kind
        return KanjiPracticeModel(
            entries: round.entries, practised: entries.filter { practised.contains(String($0.character)) },
            checker: KanjiAnswerChecker(entries: entries),
            schedule: { character, passed in
                switch kind {
                case .learn: reviews.learn(.kanji(character))
                case .review: reviews.review(.kanji(character), passed: passed)
                case .again: nil
                }
            },
            recorder: { quizHistory.record($0) }
        )
    }
}

// MARK: - A new kanji

private struct KanjiIntroPage: View {
    let entry: KanjiEntry
    let index: Int
    let count: Int
    let onQuit: () -> Void
    let onNext: () -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                QuizHeader(index: index, count: count, score: nil, onQuit: onQuit)
                QuizPromptCard(fillsWidth: true) {
                    VStack(spacing: 8) {
                        KanjiGlyph(character: entry.character)
                        Text(entry.meanings.joined(separator: ", "))
                            .font(.title2.weight(.bold))
                            .foregroundStyle(palette.ink)
                            .multilineTextAlignment(.center)
                        Text(KanjiDisplay.strokeSummary(entry))
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                }
                KanjiReadingRows(entry: entry, isShort: true)
                    .id(entry.character)
                    .paperCard(cornerRadius: 14)
            }
            .padding()
        }
        .quizAdvanceBar(isVisible: true, title: index + 1 < count ? "Next" : "Start typing", action: onNext)
    }
}

private struct KanjiGlyph: View {
    let character: Character
    @Environment(\.palette) private var palette
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 96

    var body: some View {
        Text(String(character))
            .font(.custom("HiraMinProN-W6", fixedSize: min(size, 150)))
            .foregroundStyle(palette.ink)
            .environment(\.locale, Locale(identifier: "ja"))
    }
}

// MARK: - A question

private struct KanjiQuestionPage: View {
    let model: KanjiPracticeModel
    let onQuit: () -> Void
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var text = ""
    @FocusState private var isTyping: Bool

    private var isBlank: Bool { text.allSatisfy(\.isWhitespace) }

    var body: some View {
        if let question = model.question, let entry = model.entry {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(spacing: 16) {
                        QuizHeader(index: model.doneCount, count: model.questionCount, score: model.score, onQuit: onQuit)
                        QuizPromptCard(fillsWidth: true) {
                            VStack(spacing: 4) {
                                KanjiGlyph(character: entry.character)
                                Text(KanjiDisplay.ask(question.ask))
                                    .font(.headline)
                                    .foregroundStyle(palette.ink)
                            }
                        }
                        field(question)
                        if let answer = model.answer {
                            feedback(answer, question: question, entry: entry).id("feedback")
                        } else {
                            if model.isUnreadable {
                                Text(KanjiDisplay.unreadable(question.ask))
                                    .font(.subheadline)
                                    .foregroundStyle(palette.ink)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            buttons(question.ask)
                        }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                // Once "Next" and the keyboard have taken or left their room, which the scroll depends on.
                .task(id: model.answer) {
                    guard model.answer != nil else { return }
                    // Twice, as the keyboard can still be moving the first time.
                    for delay in [350, 500] {
                        try? await Task.sleep(for: .milliseconds(delay))
                        guard !Task.isCancelled else { return }
                        withAnimation {
                            if typeSize.isAccessibilitySize {
                                // Taller than the screen: start at its first line.
                                scroller.scrollTo("feedback", anchor: .top)
                            } else {
                                scroller.scrollTo("end", anchor: .bottom)
                            }
                        }
                    }
                }
                .onChange(of: model.answer) { _, answer in
                    guard let answer else { return }
                    AccessibilityNotification.Announcement(
                        answer.isRight ? "Correct" : KanjiDisplay.missTitle(answer, question)
                    ).post()
                }
            }
            .safeAreaInset(edge: .bottom) {
                if model.answer != nil {
                    Button(model.isLast ? "See results" : "Next", systemImage: "arrow.right", action: next)
                        .labelStyle(.titleAndIcon)
                        .buttonStyle(.paper)
                        // While the field has focus, Return comes through its submit instead.
                        .keyboardShortcut(isTyping ? nil : .defaultAction)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                }
            }
            .onAppear { isTyping = true }
        }
    }

    // MARK: Typing

    private func field(_ question: KanjiPracticeModel.Question) -> some View {
        let tone = model.answer.map { $0.isRight ? QuizFeedbackTone.correct : .wrong }
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(tone == nil ? KanjiDisplay.fieldLabel(question.ask) : "Your answer")
                    .font(.caption)
                    .foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
                TextField(KanjiDisplay.fieldLabel(question.ask), text: $text,
                          prompt: Text(model.answer == nil ? "" : "No answer").foregroundStyle(palette.muted))
                    .keyboard(question.ask == .reading ? .japanese : .other)
                    .textFieldStyle(.plain)
                    .font(.title2)
                    .foregroundStyle(palette.ink)
                    .strikethrough(tone == .wrong && !text.isEmpty, color: palette.mark)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    // One label throughout: a keyboard that stays up keeps the one it opened with.
                    .submitLabel(.done)
                    .environment(\.locale, Locale(identifier: question.ask == .reading ? "ja" : "en"))
                    .focused($isTyping)
                    .onSubmit { submit(question.ask) }
                    .onChange(of: text) { _, new in edited(new) }
                if typeSize.isAccessibilitySize { kana(question.ask) }
            }
            if !typeSize.isAccessibilitySize { kana(question.ask) }
            if let tone {
                Image(systemName: tone == .correct ? "checkmark" : "xmark")
                    .font(.body.weight(.bold))
                    .foregroundStyle(tone.tint(palette))
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(tone?.soft(palette) ?? palette.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(tone?.tint(palette) ?? palette.rule, lineWidth: tone == nil ? 1 : 1.5)
        )
    }

    /// The kana for the romaji typed so far. Shown beside it, not written into the field: writing into a field
    /// while someone types fast loses letters.
    @ViewBuilder
    private func kana(_ ask: KanjiAsk) -> some View {
        let kana = Romaji.typing(text)
        if ask == .reading, model.answer == nil, kana != text {
            Text(kana)
                .font(.title2)
                .foregroundStyle(palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .environment(\.locale, Locale(identifier: "ja"))
        }
    }

    /// Keeps the text as it was once answered.
    private func edited(_ new: String) {
        if let answer = model.answer {
            if new != answer.text { text = answer.text }
        } else {
            model.edited()
        }
    }

    @ViewBuilder
    private func buttons(_ ask: KanjiAsk) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            Button("I don’t know") {
                text = ""
                model.giveUp()
                isTyping = false
            }
            .buttonStyle(.paperSecondary)
            Button("Check") { check(ask) }
                .buttonStyle(.paper)
                .disabled(isBlank)
        }
    }

    /// Return in the field: checks, or goes on after the answer.
    private func submit(_ ask: KanjiAsk) {
        guard model.answer == nil else { return next() }
        check(ask)
        // Return can take the focus away by itself, after this.
        if keepsKeyboard { Task { isTyping = true } }
    }

    private func check(_ ask: KanjiAsk) {
        guard !isBlank else { return }
        // The answer shows as kana from here on, and a final n is an ん.
        let answer = ask == .reading ? Romaji.finished(text) ?? text : text
        model.submit(answer)
        if model.answer != nil { text = answer }
        if !keepsKeyboard { isTyping = false }
    }

    /// The keyboard makes room for a miss's feedback, and for any at the largest text sizes. After a right
    /// answer it stays, ready for the next question.
    private var keepsKeyboard: Bool {
        guard let answer = model.answer else { return true }
        return answer.isRight && !typeSize.isAccessibilitySize
    }

    private func next() {
        model.advance()
        text = ""
        isTyping = true
    }

    // MARK: Feedback

    private func feedback(
        _ answer: KanjiPracticeModel.Answer, question: KanjiPracticeModel.Question, entry: KanjiEntry
    ) -> some View {
        QuizFeedbackCard(tone: answer.isRight ? .correct : .wrong) {
            VStack(alignment: .leading, spacing: 10) {
                Text(answer.isRight ? "Correct!" : KanjiDisplay.missTitle(answer, question))
                    .font(.headline)
                switch question.ask {
                case .meaning: Text(entry.meanings.joined(separator: ", "))
                case .reading: KanjiReadingRows(entry: entry, isShort: true).id(entry.character)
                }
                if !answer.isRight {
                    Text("You’ll see this again before the round ends.").font(.subheadline)
                }
                if model.canCountAsRight {
                    Button("Count as right") { model.countAsRight() }
                        .buttonStyle(.paperSecondaryInline)
                        .accessibilityHint("Use it when your answer means the same")
                }
            }
        }
    }
}

// MARK: - Results

private struct KanjiPracticeResults: View {
    let kind: KanjiPracticeRound.Kind
    let model: KanjiPracticeModel
    let onDone: () -> Void
    let onPractiseMissed: ([KanjiEntry]) -> Void
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    private var missed: [KanjiPracticeModel.Result] { model.results.filter { !$0.passed } }
    private var passed: [KanjiPracticeModel.Result] { model.results.filter(\.passed) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                QuizScoreCard(title: title, score: model.score, count: model.questionCount, lines: lines)
                if !missed.isEmpty { section("To look at again", missed) }
                if !passed.isEmpty { section(kind == .review ? "Moved up" : "Right first time", passed) }
            }
            .padding()
        }
        .quizResultsActions(
            practise: missed.isEmpty ? nil : "Practise missed", onPractise: { onPractiseMissed(missed.map(\.entry)) },
            onDone: onDone
        )
    }

    private var title: String {
        switch kind {
        case .learn: model.results.count == 1 ? "1 new kanji" : "\(model.results.count) new kanji"
        case .review: "Reviews done"
        case .again: "Practice done"
        }
    }

    private var lines: [String] {
        switch kind {
        case .learn: ["The first review is tomorrow."]
        case .again: ["This round doesn’t change your reviews."]
        case .review:
            [
                passed.isEmpty ? nil : "\(KanjiDisplay.count(passed.count)) moved up",
                missed.isEmpty ? nil : "\(KanjiDisplay.count(missed.count)) \(missed.count == 1 ? "comes" : "come") back tomorrow",
            ].compactMap(\.self)
        }
    }

    private func section(_ title: String, _ results: [KanjiPracticeModel.Result]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title)
            VStack(spacing: 0) {
                ForEach(results) { result in
                    if result != results.first { Divider().overlay(palette.rule) }
                    row(result)
                }
            }
            .paperCard(cornerRadius: 14)
        }
    }

    private func row(_ result: KanjiPracticeModel.Result) -> some View {
        let when = result.card.map { KanjiDisplay.when($0.due) }
        return HStack(spacing: 12) {
            Text(String(result.entry.character))
                .font(.headword(.title2))
                .foregroundStyle(palette.ink)
                .frame(minWidth: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.entry.meanings.joined(separator: ", ")).foregroundStyle(palette.ink)
                // Beside the meanings it would break inside a word.
                if let when, typeSize.isAccessibilitySize {
                    Text(when).font(.subheadline).foregroundStyle(palette.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: result.passed ? "checkmark" : "xmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(result.passed ? palette.good : palette.mark)
                .accessibilityLabel(result.passed ? "Right" : "Missed")
            if let when, !typeSize.isAccessibilitySize {
                Text(when)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .fixedSize()
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}
