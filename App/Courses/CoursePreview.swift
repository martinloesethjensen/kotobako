#if DEBUG
import SwiftUI
import VerbKit

/// An in-memory catalogue for the previews: nothing is read from or written to the app's data.
enum CoursePreview {
    struct Fetcher: VerbDataFetching {
        /// The courses sync never answers, so the section stays "loading".
        var hangs = false

        func fetchCoursesManifest() async throws -> CoursesManifest? {
            if hangs { try await Task.sleep(for: .seconds(3600)) }
            return nil
        }

        func fetchCoursesData() async throws -> Data { throw VerbSyncError.offline }
        func fetchManifest() async throws -> VerbManifest { throw VerbSyncError.offline }
        func fetchVerbData() async throws -> Data { throw VerbSyncError.offline }
        func fetchGrammarManifest() async throws -> GrammarManifest? { nil }
        func fetchGrammarData() async throws -> Data { throw VerbSyncError.offline }
        func fetchFuriganaManifest() async throws -> FuriganaManifest? { nil }
        func fetchFuriganaData() async throws -> Data { throw VerbSyncError.offline }
        func fetchWordsManifest() async throws -> WordsManifest? { nil }
        func fetchWordsData() async throws -> Data { throw VerbSyncError.offline }
        func fetchCountersManifest() async throws -> CountersManifest? { nil }
        func fetchCountersData() async throws -> Data { throw VerbSyncError.offline }
        func fetchFormsManifest() async throws -> FormsManifest? { nil }
        func fetchFormsData() async throws -> Data { throw VerbSyncError.offline }
        func fetchKanjiManifest() async throws -> KanjiManifest? { nil }
        func fetchKanjiData() async throws -> Data { throw VerbSyncError.offline }
    }

    struct Persisting: CoursesPersisting {
        var file: CoursesDataFile?
        func loadCourses() throws -> CoursesDataFile? { file }
        func replaceCourses(with file: CoursesDataFile) throws {}
    }

    static let empty = CoursesDataFile(version: "1.0.0", courses: [], withdrawn: [])

    static let samples = CoursesDataFile(version: "1.0.0", courses: [
        CatalogueCourse(
            id: "sample1", revision: 1, since: "2026-11-10", title: "はじめの日本語",
            summary: "Everyday verbs and the て-form, one small step at a time.", levels: [.n5],
            author: CourseCredit(name: "Kenji", role: .teacher),
            lessons: [
                CatalogueLesson(
                    id: "l1", title: "朝・Morning routine", goal: "Say what you do each morning.",
                    note: "Learn the ます forms first; 食べます is the one to know by heart.",
                    items: allKinds),
                CatalogueLesson(id: "l2", title: "Nothing here yet", goal: "Look around.", items: []),
            ]),
        CatalogueCourse(
            id: "sample2", revision: 1, since: "2026-12-02", title: "Talking with friends",
            summary: "Casual speech for people who already know the polite forms.", levels: [.n4, .n3],
            author: CourseCredit(name: nil, role: .native),
            copiedFrom: CopiedFrom(title: "はじめの日本語", author: CourseCredit(name: "Kenji", role: .teacher)),
            lessons: []),
    ], withdrawn: [])

    /// Real ids, so a preview with the bundled data shows all five kinds.
    private static let allKinds = [
        ItemRef(kind: .verb, id: "たべる"),
        ItemRef(kind: .word, id: "i-adjective:おおきい"),
        ItemRef(kind: .grammar, id: "particle-wa-ga"),
        ItemRef(kind: .grammar, id: "n-desu"),
        ItemRef(kind: .counter, id: "tsu"),
        ItemRef(kind: .verb, id: "のむ"),
        ItemRef(kind: .example, id: "iyk45k", source: .verbs),
        ItemRef(kind: .example, id: "83a53e", source: .grammar),
        ItemRef(kind: .example, id: "ypnj5w", source: .counters),
    ]

    static let textbooks = [
        Textbook(id: "genki-1", title: "Genki I", lessons: 12),
        Textbook(id: "genki-2", title: "Genki II", firstLesson: 13, lessons: 23),
    ]

    @MainActor
    static func catalogue(file: CoursesDataFile?, online: Bool = true, hangs: Bool = false) -> CourseCatalogueStore {
        let store = CourseCatalogueStore(
            syncService: CoursesSyncService(
                fetcher: Fetcher(hangs: hangs), syncState: UserDefaultsSyncStateStore(defaults: defaults)),
            persisting: Persisting(file: file),
            isOnline: { online }
        )
        store.loadCached()
        return store
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: "preview.courses") ?? .standard }

    /// Defaults for a preview with data, emptied first: a remembered version would keep the bundled
    /// data out of the new in-memory stores.
    private static func freshDefaults() -> UserDefaults {
        let name = "preview.courses.data"
        let fresh = UserDefaults(suiteName: name) ?? .standard
        fresh.removePersistentDomain(forName: name)
        return fresh
    }

    /// A lesson with all five kinds: in My course, or looked at before starting.
    @MainActor
    static func lesson(furigana: Bool, isStarted: Bool = true) -> some View {
        let course = samples.courses[0]
        let mine = CourseStore(defaults: freshDefaults())
        mine.start(course: course)
        let place: CourseLessonView.Place = if isStarted, let id = mine.course?.lessons.first?.id {
            .myCourse(id)
        } else {
            .preview(course, index: 0)
        }
        return host(file: samples, mine: mine, hasData: true) { CourseLessonView(place) }
            .withFurigana(furigana)
    }

    // MARK: - Updates

    enum CourseState { case current, updated, withdrawn }

    /// "sample1" as it was started, as its author grew it, and as offered now: a lesson with something new,
    /// one with an item taken out that the learner had added, one renamed, a new one and one taken out.
    private static func everyday(_ revision: Int) -> CatalogueCourse {
        func verbs(_ ids: String...) -> [ItemRef] { ids.map { ItemRef(kind: .verb, id: $0) } }
        var course = samples.courses[0]
        course.revision = revision
        course.lessons = [
            CatalogueLesson(id: "l1", title: "朝・Morning routine", goal: "Say what you do each morning.",
                            items: verbs("おきる", "たべる") + (revision == 3 ? verbs("のむ") : [])),
            CatalogueLesson(id: "l2", title: "買い物・Shopping", goal: "Buy something.",
                            items: verbs("かう") + (revision == 2 ? verbs("みせる") : [])
                                + (revision == 3 ? [ItemRef(kind: .counter, id: "tsu")] : verbs("まつ"))),
            CatalogueLesson(id: "l3", title: revision == 3 ? "友だちと話す" : "Friends", goal: "Talk.", items: verbs("はなす", "あう")),
        ]
        course.lessons.append(revision == 3
            ? CatalogueLesson(id: "l5", title: "夜・Evening", goal: "Say how the day ends.",
                              items: verbs("みる", "ねる") + [.grammar("n-desu"), ItemRef(kind: .word, id: "i-adjective:おおきい")])
            : CatalogueLesson(id: "l4", title: "Old lesson", goal: "Look around.", items: verbs("かく")))
        return course
    }

    /// The learner's My course with lesson 1 done and みせる added to lesson 2, and the file on offer.
    @MainActor
    private static func started(_ state: CourseState) -> (mine: CourseStore, file: CoursesDataFile) {
        func context(_ course: CatalogueCourse?, withdrawn: Set<String> = []) -> CourseContext {
            CourseContext(points: [], textbooks: textbooks, catalogue: course.map { [$0] } ?? [], withdrawn: withdrawn,
                          known: KnownItems())
        }
        let mine = CourseStore(defaults: freshDefaults())
        mine.start(course: everyday(1))
        if let lessons = mine.course?.resolved(in: context(everyday(1))) {
            mine.setDone(true, lesson: lessons[0].id, in: context(everyday(1)))
            mine.edit { $0.add(ItemRef(kind: .verb, id: "みせる"), to: lessons[1].id, in: context(everyday(1))) }
        }
        mine.acknowledge("sample1", in: context(everyday(2)))
        mine.edit { _ = $0.addLesson(named: "My own words") }
        switch state {
        case .current:
            return (mine, CoursesDataFile(version: "1.0.0", courses: [everyday(2)], withdrawn: []))
        case .updated:
            mine.reconcile(in: context(everyday(3)))
            return (mine, CoursesDataFile(version: "1.0.1", courses: [everyday(3)], withdrawn: []))
        case .withdrawn:
            mine.reconcile(in: context(nil, withdrawn: ["sample1"]))
            return (mine, CoursesDataFile(version: "1.0.1", courses: [], withdrawn: ["sample1"]))
        }
    }

    /// My course following a course that is as it was, was updated, or was withdrawn.
    @MainActor
    static func myCourse(_ state: CourseState) -> some View {
        let (mine, file) = started(state)
        return host(file: file, mine: mine, hasData: true) { MyCourseView() }
            .withFurigana()
    }

    /// The course page with the update notice.
    @MainActor
    static func updatedOverview() -> some View {
        let (mine, file) = started(.updated)
        return host(file: file, mine: mine, hasData: true) { CourseOverviewView(courseID: "sample1", onFinish: {}) }
            .withFurigana()
    }

    /// The What changed sheet, once the data has loaded.
    @MainActor
    static func whatChanged() -> some View {
        let (mine, file) = started(.updated)
        return host(file: file, mine: mine, hasData: true) { WhatChangedHost(course: everyday(3)) }
            .withFurigana()
    }

    private struct WhatChangedHost: View {
        let course: CatalogueCourse
        @Environment(VerbStore.self) private var verbStore
        @Environment(WordsStore.self) private var wordsStore
        @Environment(CountersStore.self) private var countersStore
        @Environment(CourseStore.self) private var courseStore
        @Environment(CourseCatalogueStore.self) private var catalogue

        var body: some View {
            let context = CourseContext.current(
                verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue)
            if !countersStore.counters.isEmpty, let mine = courseStore.course,
               let update = mine.pendingUpdates(in: context).first {
                WhatChangedSheet(changed: WhatChanged(
                    course: course, changes: update.changes, before: mine, after: mine, context: context
                ) {
                    LessonItem.resolve($0, verbs: verbStore.verbs, words: wordsStore.words,
                                       grammar: verbStore.grammarPoints, counters: countersStore.counters)
                })
            }
        }
    }

    /// A screen with every store it reads, all in memory. The data stores are empty unless `hasData`,
    /// which loads the app's bundled data.
    @MainActor @ViewBuilder
    static func host(
        file: CoursesDataFile?, online: Bool = true, hangs: Bool = false, mine: CourseStore? = nil, hasData: Bool = false,
        @ViewBuilder content: () -> some View
    ) -> some View {
        if let container = try? VerbModelContainer.makeInMemory() {
            let store = catalogue(file: file, online: online, hangs: hangs)
            let fetcher = Fetcher()
            let syncState = UserDefaultsSyncStateStore(defaults: hasData ? freshDefaults() : defaults)
            let context = container.mainContext
            let verbs = VerbStore(
                syncService: VerbSyncService(fetcher: fetcher, syncState: syncState),
                persisting: SwiftDataVerbPersisting(modelContext: context),
                networkMonitor: NetworkMonitor(),
                grammarSyncService: GrammarSyncService(fetcher: fetcher, syncState: syncState),
                grammarPersisting: SwiftDataGrammarPersisting(modelContext: context),
                bundledVerbs: hasData ? .load(named: "verbs") : nil,
                bundledGrammar: hasData ? .load(named: "grammar") : nil)
            let words = WordsStore(
                syncService: WordsSyncService(fetcher: fetcher, syncState: syncState),
                persisting: SwiftDataWordsPersisting(modelContext: context),
                bundled: hasData ? .load(named: "words") : nil)
            let counters = CountersStore(
                syncService: CountersSyncService(fetcher: fetcher, syncState: syncState),
                persisting: SwiftDataCountersPersisting(modelContext: context),
                bundled: hasData ? .load(named: "counters") : nil)
            NavigationStack { content() }
                .environment(store)
                .environment(verbs)
                .environment(words)
                .environment(counters)
                .environment(mine ?? CourseStore(defaults: defaults))
                .environment(FormCatalogueStore(
                    syncService: FormsSyncService(fetcher: fetcher, syncState: syncState),
                    persisting: SwiftDataFormCataloguePersisting(modelContext: context)))
                .environment(QuizHistoryStore(persisting: SwiftDataQuizHistoryPersisting(modelContext: context)))
                .environment(ReviewStore(persisting: SwiftDataReviewCardPersisting(modelContext: context)))
                .environment(QuizSessionStore(defaults: defaults))
                .task { await store.start() }
                .task {
                    guard hasData else { return }
                    await verbs.start()
                    await words.start()
                    await counters.start()
                }
                .themedRoot()
        }
    }

    @MainActor
    static func picker(file: CoursesDataFile?, online: Bool = true, hangs: Bool = false) -> some View {
        host(file: file, online: online, hangs: hangs) {
            Picker()
        }
    }

    /// The picker with the destination its host gives it, so the rows open their overviews.
    private struct Picker: View {
        @State private var selection: CoursePickerSelection?

        var body: some View {
            CoursePickerView(textbooks: textbooks, selection: $selection, onStartEmpty: {})
                .navigationDestination(item: $selection) { selection in
                    CourseSelectionView(selection: selection) { self.selection = nil }
                }
        }
    }
}

private extension View {
    /// The furigana setting and the bundled readings.
    func withFurigana(_ isOn: Bool = true) -> some View {
        environment(\.furiganaEnabled, isOn)
            .environment(\.furiganaDictionary, BundledData<FuriganaDataFile>.load(named: "furigana")
                .map { FuriganaDictionary(file: $0.value) })
    }
}
#endif
