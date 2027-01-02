import SwiftUI
import VerbKit

/// One lesson of My course, or of a course the learner is looking at before starting it: its goal and
/// note, the items in teaching order, and (in My course) practising it and marking it done.
///
/// The lesson is looked up when the screen appears and kept, so a data update can't move things under
/// the learner. It is looked up again after the learner's own edit, on previous and next, and when
/// data that was still missing arrives.
struct CourseLessonView: View {
    enum Place: Hashable {
        case myCourse(UUID)
        /// Read only. The course is the one the overview showed, started or not.
        case preview(CatalogueCourse, index: Int)
    }

    /// What the screen shows, fixed at the time it was looked up.
    private struct Shown {
        /// The lesson of My course; nil in a preview.
        var mine: CourseLesson?
        var name: String
        /// Where the lesson comes from, over its name.
        var origin: String?
        var goal: String?
        var note: String?
        var author: CourseCredit?
        var items: [LessonItem]
        var practice: [LessonPracticeOption] = []
        var number: Int
        var count: Int
        var previous: Place?
        var next: Place?
    }

    private enum Quiz {
        case verbForms([QuizQuestion])
        case particles([ParticleQuestion])
        case connections([ConnectionQuestion])
        case counters([CounterQuestion])

        /// Only the verb quiz keeps the learner's place.
        var canResume: Bool {
            if case .verbForms = self { true } else { false }
        }
    }

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openFromSheet) private var openFromSheet
    @Environment(SheetQuiz.self) private var sheetQuiz: SheetQuiz?
    @Environment(VerbStore.self) private var verbStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var catalogue
    @Environment(QuizHistoryStore.self) private var quizHistory
    @Environment(ReviewStore.self) private var reviews
    @AppStorage("quizQuestionCount", store: .appGroup) private var quizQuestionCount = 10

    @State private var place: Place
    @State private var shown: Shown?
    /// Looked up and not there: deleted, or My course was reset.
    @State private var isMissing = false
    /// Nil shows every kind.
    @State private var filter: ItemKind?
    @State private var choosingQuiz = false
    @State private var quiz: Quiz?
    /// What to open once the quiz's cover has closed: a page it links to, or a link that arrived.
    @State private var linkAfterQuiz: URL?
    @State private var editing: EditedLesson?
    @State private var dialogs = LessonDialogs()

    init(_ place: Place) {
        _place = State(initialValue: place)
    }

    /// Which data has arrived. A lesson opened before some of it is looked up again when one turns true. A
    /// later update of data that was there changes nothing, nor does data going away (the only course
    /// withdrawn): the lesson stays as it was opened.
    private var arrived: [Bool] {
        [!verbStore.verbs.isEmpty, !verbStore.grammarPoints.isEmpty, !wordsStore.words.isEmpty,
         !countersStore.counters.isEmpty, !catalogue.courses.isEmpty]
    }

    private var context: CourseContext {
        .current(verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue)
    }

    var body: some View {
        ZStack {
            if let shown {
                page(shown)
            } else if isMissing {
                PaperEmptyState("Lesson not found", message: "It isn't in My course any more.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .paperBackground()
        .navigationTitle(shown.map { "Lesson \($0.number) of \($0.count)" } ?? "Lesson")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { if let shown { toolbar(shown) } }
        .onAppear(perform: lookUp)
        .holdsCourseUpdates()
        .onChange(of: arrived) { old, new in
            if zip(old, new).contains(where: { !$0 && $1 }) { lookUp() }
        }
        .sheet(item: $editing, onDismiss: lookUpAfterEdit) { LessonEditorSheet(lessonID: $0.id) }
        .lessonDialogs($dialogs, onRename: lookUpAfterEdit, onDelete: lookUpAfterEdit)
        .quizCover($quiz, onDismiss: openLinkAfterQuiz) { quiz in
            quizScreen(quiz)
                .leaveQuizAlert(link: waitingLink, canResume: quiz.canResume, onLeave: leaveQuiz)
                // A quiz's link to a page closes the quiz first, then the sheet this lesson is in.
                .environment(\.openRoute, OpenRouteAction { leaveQuiz(for: $0.url) })
                .onDisappear { sheetQuiz?.isRunning = false }
        }
        .onChange(of: quiz != nil) { _, isRunning in sheetQuiz?.isRunning = isRunning }
        // The lookup and stroke-order sheets of the text menus link to pages too.
        .environment(\.openRoute, openFromSheet)
    }

    private var waitingLink: Binding<URL?> {
        Binding(get: { sheetQuiz?.waitingLink }, set: { sheetQuiz?.waitingLink = $0 })
    }

    @ToolbarContentBuilder
    private func toolbar(_ shown: Shown) -> some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Previous lesson", systemImage: "chevron.up") { move(to: shown.previous) }
                .disabled(shown.previous == nil)
            Button("Next lesson", systemImage: "chevron.down") { move(to: shown.next) }
                .disabled(shown.next == nil)
            if let mine = shown.mine {
                Menu("Lesson actions", systemImage: "ellipsis") {
                    Button("Edit lesson…", systemImage: "list.bullet") { editing = EditedLesson(id: mine.id) }
                    Button("Rename…", systemImage: "pencil") { dialogs.rename(mine) }
                    Button("Delete lesson", systemImage: "trash", role: .destructive) { dialogs.delete(mine) }
                }
            }
        }
    }

    // MARK: - Looking the lesson up

    private func move(to place: Place?) {
        guard let place else { return }
        self.place = place
        filter = nil
        lookUp()
    }

    private func lookUp() {
        shown = switch place {
        case let .myCourse(id): lessonOfMine(id)
        case let .preview(course, index): preview(course, index: index)
        }
        isMissing = shown == nil
        // Stored now, so "Mark done" and edits work even if an update removes the lesson while it is open.
        if case let .myCourse(id) = place { courseStore.keepLesson(id, in: context) }
    }

    /// After the learner's own change: the lesson as it is now, or back to My course if it is gone.
    private func lookUpAfterEdit() {
        guard case let .myCourse(id) = place else { return }
        if let changed = lessonOfMine(id) { shown = changed } else { dismiss() }
    }

    private func lessonOfMine(_ id: UUID) -> Shown? {
        let context = context
        let lessons = courseStore.course?.orderedLessons(in: context) ?? []
        guard let index = lessons.firstIndex(where: { $0.id == id }) else { return nil }
        let lesson = lessons[index]
        var origin: String?
        var author: CourseCredit?
        switch lesson.source {
        case let .course(key):
            let course = courseStore.course?.courseCopy(key.course, in: context)
            origin = course?.title
            author = course?.author
        case let .textbook(key):
            // An unrenamed textbook lesson already names its book.
            let title = context.textbooks.first { $0.id == key.book }?.title
            origin = title.flatMap { lesson.name.hasPrefix($0) ? nil : $0 }
        case nil:
            origin = "Your own lesson"
        }
        return Shown(
            mine: lesson, name: lesson.name, origin: origin, goal: lesson.goal, note: lesson.note, author: author,
            items: items(lesson.items),
            practice: LessonPractice.options(
                for: lesson.items, verbs: verbStore.verbs, words: wordsStore.words, grammar: verbStore.grammarPoints,
                counters: countersStore.counters, levels: LevelSettings.load()
            ),
            number: index + 1, count: lessons.count,
            previous: index > 0 ? .myCourse(lessons[index - 1].id) : nil,
            next: index + 1 < lessons.count ? .myCourse(lessons[index + 1].id) : nil
        )
    }

    private func preview(_ course: CatalogueCourse, index: Int) -> Shown? {
        guard course.lessons.indices.contains(index) else { return nil }
        let lesson = course.lessons[index]
        return Shown(
            name: lesson.title, origin: course.title, goal: lesson.goal, note: lesson.note, author: course.author,
            items: items(lesson.items(knownTo: context.known)),
            number: index + 1, count: course.lessons.count,
            previous: index > 0 ? .preview(course, index: index - 1) : nil,
            next: index + 1 < course.lessons.count ? .preview(course, index: index + 1) : nil
        )
    }

    private func items(_ refs: [ItemRef]) -> [LessonItem] {
        LessonItem.resolve(refs, verbs: verbStore.verbs, words: wordsStore.words, grammar: verbStore.grammarPoints,
                           counters: countersStore.counters)
    }

    // MARK: - Page

    private func page(_ shown: Shown) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header(shown)
                if let goal = shown.goal, !goal.isEmpty { goalCard(goal) }
                if let note = shown.note, !note.isEmpty { noteCard(note, author: shown.author) }
                itemSection(shown.items)
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding()
            .frame(maxWidth: .infinity)
        }
        // Another lesson starts at its top, with its examples' English hidden.
        .id(place)
        .safeAreaInset(edge: .bottom) {
            if let mine = shown.mine { bottomBar(mine, practice: shown.practice) }
        }
    }

    private func header(_ shown: Shown) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let origin = shown.origin {
                JapaneseText(origin)
                    .breaksBetweenPhrases()
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            JapaneseText(shown.name)
                .breaksBetweenPhrases()
                .font(.title.weight(.bold))
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            if shown.mine?.unreviewed == true { UnreviewedLabel() }
        }
    }

    private func goalCard(_ goal: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("After this lesson you can")
                .font(.subheadline)
                .foregroundStyle(palette.muted)
            JapaneseText(goal)
                .font(.headline)
                .foregroundStyle(palette.ink)
        }
        .paperCard()
        .accessibilityElement(children: .combine)
    }

    private func noteCard(_ note: String, author: CourseCredit?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            JapaneseText(CourseWording.noteTitle(author))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.muted)
            JapaneseText(note)
                .foregroundStyle(palette.ink)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(palette.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Items

    private func itemSection(_ items: [LessonItem]) -> some View {
        let kinds = ItemKind.allCases.filter { kind in items.contains { $0.ref.kind == kind } }
        // The picked kind may be gone after an edit.
        let filter = filter.flatMap { kinds.contains($0) ? $0 : nil }
        let visible = items.filter { filter == nil || $0.ref.kind == filter }
        let examples = visible.filter { $0.ref.kind == .example }
        let others = visible.filter { $0.ref.kind != .example }
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader("In this lesson") {
                Text("in teaching order")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            if items.isEmpty {
                PaperEmptyState("No items", message: emptyMessage)
            } else {
                WrappingFlowLayout(spacing: 8) {
                    chip("All \(items.count)", isOn: filter == nil) { self.filter = nil }
                    ForEach(kinds, id: \.self) { kind in
                        let count = items.filter { $0.ref.kind == kind }.count
                        chip("\(CourseWording.plural(kind)) \(count)", isOn: filter == kind) { self.filter = kind }
                    }
                }
                if !others.isEmpty { card(others, ruled: false) }
                if !examples.isEmpty { card(examples, ruled: true) }
                Text("Verbs, grammar and counters open their own page. Words and examples can be read aloud.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
        }
    }

    private var emptyMessage: String {
        if case .myCourse = place { "Add grammar with Edit lesson in the menu above." } else { "" }
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { FilterChip(title, isOn: isOn) }
            .buttonStyle(.plain)
    }

    private func card(_ items: [LessonItem], ruled: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items) { item in
                if item.id != items.first?.id { PaperDivider() }
                LessonItemRow(item: item)
            }
        }
        .paperCard(cornerRadius: 14, ruled: ruled)
    }

    // MARK: - Practise and done

    private func bottomBar(_ mine: CourseLesson, practice: [LessonPracticeOption]) -> some View {
        VStack(spacing: 6) {
            // Side by side when both labels fit on one line, else one above the other (large text).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { barButtons(mine, practice: practice) }
                VStack(spacing: 8) { barButtons(mine, practice: practice) }
            }
            if practice.isEmpty {
                Text("Nothing to practise in this lesson yet.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
            }
        }
        .confirmationDialog("Practise this lesson", isPresented: $choosingQuiz, titleVisibility: .visible) {
            ForEach(practice, id: \.self) { option in
                Button(CourseWording.practice(option)) { start(option) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .courseBar()
    }

    @ViewBuilder
    private func barButtons(_ mine: CourseLesson, practice: [LessonPracticeOption]) -> some View {
        Button("Practise this lesson") {
            if practice.count == 1 { start(practice[0]) } else { choosingQuiz = true }
        }
        .buttonStyle(.paper)
        .disabled(practice.isEmpty)
        Button { setDone(!mine.isDone, lesson: mine.id) } label: {
            Group {
                if mine.isDone {
                    Label("Done", systemImage: "checkmark").foregroundStyle(palette.good)
                } else {
                    Text("Mark done")
                }
            }
            // As tall as the button beside it.
            .frame(minHeight: 50)
        }
        .buttonStyle(.paperSecondaryInline)
        .accessibilityAddTraits(mine.isDone ? .isSelected : [])
        .accessibilityHint(mine.isDone ? "Marks this lesson as not done" : "")
    }

    private func setDone(_ isDone: Bool, lesson id: UUID) {
        courseStore.setDone(isDone, lesson: id, in: context)
        shown?.mine?.isDone = isDone
    }

    private func start(_ option: LessonPracticeOption) {
        let count = quizQuestionCount
        let verbs = verbStore.verbs, grammar = verbStore.grammarPoints
        func some<Question>(_ questions: [Question], _ quiz: ([Question]) -> Quiz) -> Quiz? {
            questions.isEmpty ? nil : quiz(questions)
        }
        quiz = switch option {
        case let .verbForms(ids):
            some(LessonPractice.verbQuestions(verbIDs: ids, verbs: verbs, count: count), Quiz.verbForms)
        case let .particles(grammarIDs, verbIDs):
            some(LessonPractice.particleQuestions(
                grammarIDs: grammarIDs, verbIDs: verbIDs, grammar: grammar, verbs: verbs, count: count), Quiz.particles)
        case let .connections(ids):
            some(LessonPractice.connectionQuestions(
                grammarIDs: ids, grammar: grammar, verbs: verbs, words: wordsStore.words,
                levels: LevelSettings.load(), count: count), Quiz.connections)
        case let .counters(ids):
            some(LessonPractice.counterQuestions(
                counterIDs: ids, counters: countersStore.counters, count: count), Quiz.counters)
        }
        // The data changed since the lesson opened and has nothing left to ask: offer what it has now.
        if quiz == nil { lookUp() }
    }

    @ViewBuilder
    private func quizScreen(_ quiz: Quiz) -> some View {
        switch quiz {
        case let .verbForms(questions):
            QuizView(questions: questions, topic: QuizSessionTopic(topics: Set(QuizTopic.allCases)),
                     recorder: {
                         quizHistory.record($0)
                         reviews.record($0)
                     }, onDone: { self.quiz = nil })
        case let .particles(questions):
            ParticleQuizView(questions: questions, recorder: { quizHistory.record($0) }, onDone: { self.quiz = nil })
        case let .connections(questions):
            ConnectionQuizView(questions: questions, recorder: {
                quizHistory.record($0)
                reviews.record($0)
            }, onDone: { self.quiz = nil })
        case let .counters(questions):
            CounterQuizView(questions: questions, recorder: {
                quizHistory.record($0)
                reviews.record($0)
            }, onDone: { self.quiz = nil })
        }
    }

    private func leaveQuiz(for url: URL) {
        linkAfterQuiz = url
        quiz = nil
    }

    private func openLinkAfterQuiz() {
        guard let link = linkAfterQuiz else { return }
        linkAfterQuiz = nil
        sheetQuiz?.linkToOpen = link
    }
}

#if DEBUG
#Preview("Lesson, light") { CoursePreview.lesson(furigana: true) }
#Preview("Lesson, light, no furigana") { CoursePreview.lesson(furigana: false) }
#Preview("Lesson, dark") { CoursePreview.lesson(furigana: true).preferredColorScheme(.dark) }
#Preview("Lesson, dark, no furigana") { CoursePreview.lesson(furigana: false).preferredColorScheme(.dark) }
#Preview("Lesson before starting") { CoursePreview.lesson(furigana: true, isStarted: false) }
#Preview("Lesson, large text") { CoursePreview.lesson(furigana: true).dynamicTypeSize(.accessibility2) }
#endif
