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
            .environment(\.furiganaEnabled, furigana)
            .environment(\.furiganaDictionary, BundledData<FuriganaDataFile>.load(named: "furigana")
                .map { FuriganaDictionary(file: $0.value) })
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
#endif
