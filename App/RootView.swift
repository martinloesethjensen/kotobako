import SwiftUI
import CoreSpotlight
import VerbKit
import WidgetKit

struct RootView: View {
    @Environment(VerbStore.self) private var verbStore
    @Environment(FuriganaStore.self) private var furiganaStore
    @Environment(QuizHistoryStore.self) private var quizHistory
    @Environment(ReviewStore.self) private var reviews
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(KanjiStore.self) private var kanjiStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var courseCatalogue
    @Environment(DataSyncStatus.self) private var dataSyncStatus
    @Environment(FormCatalogueStore.self) private var formCatalogueStore
    @AppStorage("quizQuestionCount", store: .appGroup) private var quizQuestionCount = 10
    @AppStorage(FuriganaSetting.defaultsKey, store: .appGroup) private var showFurigana = true
    @AppStorage(ReminderScheduler.enabledKey, store: .appGroup) private var reminderEnabled = false
    @AppStorage(ReminderScheduler.minutesKey, store: .appGroup) private var reminderMinutes = ReminderScheduler.defaultMinutes
    @AppStorage(ReminderScheduler.reviewEnabledKey, store: .appGroup) private var reviewReminder = false
    @AppStorage(ReminderScheduler.reviewMinutesKey, store: .appGroup) private var reviewMinutes = StudyReminderSettings.reviewDefaultMinutes
    @AppStorage(ReminderScheduler.streakEnabledKey, store: .appGroup) private var streakReminder = false
    @AppStorage(ReminderScheduler.streakMinutesKey, store: .appGroup) private var streakMinutes = StudyReminderSettings.streakDefaultMinutes
    @AppStorage(ReminderScheduler.kanjiEnabledKey, store: .appGroup) private var kanjiReminder = false
    @AppStorage(ReminderScheduler.kanjiMinutesKey, store: .appGroup) private var kanjiMinutes = StudyReminderSettings.kanjiDefaultMinutes
    @AppStorage(LevelSettings.defaultsKey, store: .appGroup) private var hiddenLevelsRaw = ""
    @AppStorage(FavouriteKanji.defaultsKey, store: .appGroup) private var favouriteKanji = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var reminderRouter = ReminderRouter.shared
    /// The first-frame hand-off from the launch screen, once per cold launch (iOS).
    @State private var showsLaunchHandoff = true
    /// The first-run flow, on a new install only (`OnboardingProgress.begin` at launch).
    @State private var onboarding: Bool

    init(showsOnboarding: Bool = false) {
        _onboarding = State(initialValue: showsOnboarding)
    }
    /// "What form is this?" (#110): its index is built here once the verbs are in, not per lookup.
    @State private var formLookup = FormLookupStore()
    /// The furigana dictionary with dialect and place names filled in.
    @State private var furigana: FuriganaDictionary?
    @State private var selection: Verb?
    /// The verb the Examples sheet shows. Its own state, not `selection`, so a link that selects
    /// another verb can't swap the sheet's content while it closes (#12).
    @State private var examplesVerb: Verb?
    @State private var showingSettings = false
    @State private var showingGuide = false
    @State private var showingProgress = false
    @State private var quiz: QuizLaunch?
    @State private var topicSheetVerbs: [Verb]?
    @State private var pendingQuiz: QuizLaunch?
    @State private var connectionQuestions: [ConnectionQuestion]?
    @State private var pendingConnections: [ConnectionQuestion]?
    @State private var spotQuestions: [SpotMistakeQuestion]?
    @State private var pendingSpot: [SpotMistakeQuestion]?
    @State private var particleQuestions: [ParticleQuestion]?
    @State private var pendingParticles: [ParticleQuestion]?
    @State private var verbPairQuestions: [VerbPairQuestion]?
    @State private var pendingVerbPairs: [VerbPairQuestion]?
    /// Rounds the Today card starts; the other reviews use the quizzes above.
    @State private var counterQuestions: [CounterQuestion]?
    @State private var kanjiRound: KanjiPracticeRound?
    @AppStorage(TodayProgress.defaultsKey, store: .appGroup) private var todayProgressRaw = ""
    @State private var incomingRoute: Route?
    /// A course link waiting for whatever it closed, then the sheet it opens.
    @State private var pendingCourse: CourseLink?
    @State private var courseLink: CourseLink?
    /// A link that arrived during a quiz, waiting for "Leave the quiz?" to be answered.
    @State private var linkLeavingQuiz: URL?
    /// The quiz a lesson shows over a sheet, which this view doesn't present.
    @State private var sheetQuiz = SheetQuiz()
    /// Whether a lesson of My course is on screen; updates of its course wait for it to close.
    @State private var courseUpdateHold = CourseUpdateHold()
    /// Counts the links that opened something; sheets elsewhere close on it (`dismissOnLink`).
    @State private var linkArrivals = 0
    @Environment(WordBankTransferHub.self) private var wordBankTransfer
    @Environment(QuizSessionStore.self) private var quizSessions

    /// What a link opens: a verb or lesson page, a course, or a quiz (from Siri and Shortcuts).
    /// During a quiz it asks first, unless `confirmed`; a verb quiz left this way can be resumed.
    /// `closingSheet`: the link was confirmed from a quiz over a sheet, which closes now, so another
    /// quiz has to wait until it is gone.
    private func open(_ url: URL, confirmed: Bool = false, closingSheet: Bool = false) {
        func present(afterClosing isClosing: Bool, _ action: @escaping @MainActor () -> Void) {
            guard isClosing else { return action() }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                action()
            }
        }
        // A .wordbank file from Files, AirDrop or Mail: show what importing it would do.
        if url.isFileURL, url.pathExtension.lowercased() == "wordbank" {
            if !confirmed && sheetQuiz.isRunning {
                sheetQuiz.waitingLink = url
                return
            }
            showingSettings = false
            pendingCourse = nil
            courseLink = nil
            // The Grammar tab's My course sheet closes on this, so it doesn't hide the import.
            if closingSheet { linkArrivals += 1 }
            present(afterClosing: closingSheet) {
                wordBankTransfer.pendingImport = WordBankImportRequest(url: url)
            }
            return
        }
        let quizLink = QuizLink(url: url)
        // A link from outside the app must not dismiss anything for a page that doesn't exist.
        let route = Route(url: url).flatMap { route in
            route.resolve(
                verbs: verbStore.verbs, grammarPoints: verbStore.grammarPoints,
                counters: countersStore.counters, groups: countersStore.groups
            ) == nil ? nil : route
        }
        guard quizLink != nil || route != nil else { return }
        if !confirmed && sheetQuiz.isRunning {
            sheetQuiz.waitingLink = url
            return
        }
        if !confirmed && (quiz != nil || connectionQuestions != nil || spotQuestions != nil || particleQuestions != nil
            || verbPairQuestions != nil || counterQuestions != nil) {
            linkLeavingQuiz = url
            return
        }
        // A quiz cover closing in this same update would swallow a sheet opened now.
        let quizWasShowing = quiz != nil || connectionQuestions != nil || spotQuestions != nil
            || particleQuestions != nil || verbPairQuestions != nil || counterQuestions != nil
        // Anything presented over the list would hide the page the link opens.
        examplesVerb = nil
        showingSettings = false
        showingGuide = false
        showingProgress = false
        topicSheetVerbs = nil
        pendingQuiz = nil
        quiz = nil
        connectionQuestions = nil
        pendingConnections = nil
        spotQuestions = nil
        pendingSpot = nil
        particleQuestions = nil
        pendingParticles = nil
        verbPairQuestions = nil
        pendingVerbPairs = nil
        counterQuestions = nil
        pendingCourse = nil
        courseLink = nil
        linkArrivals += 1
        let isReviewLink = route == .practice(.verbs)
        if isReviewLink || quizLink?.weakSpots == true {
            // The widget and the Review reminder: the forms that are due or a Weak spots quiz, or the topic sheet
            // when none are left.
            let verbs = verbStore.verbs.visible(in: LevelSettings.load())
            let selection: QuizSelection = isReviewLink ? .reviews : .weakSpots
            let questions = questions(for: selection, verbs: verbs)
            if questions.isEmpty {
                // Open the topic sheet once the quiz cover has finished closing.
                present(afterClosing: quizWasShowing || closingSheet) { topicSheetVerbs = verbs }
            } else {
                present(afterClosing: closingSheet) { quiz = QuizLaunch(questions: questions, topic: QuizSessionTopic(selection)) }
            }
        } else if let quizLink {
            let verbs = verbStore.verbs.visible(in: LevelSettings.load())
            let topics = quizLink.topic.map { Set([$0]) } ?? Set(QuizTopic.allCases)
            let questions = buildQuestions(verbs: verbs, topics: topics, count: quizQuestionCount, kinds: QuizQuestionKind.verbKinds)
            if !questions.isEmpty {
                present(afterClosing: closingSheet) {
                    quiz = QuizLaunch(questions: questions, topic: QuizSessionTopic(topics: topics))
                }
            }
        } else if case let .course(id) = route {
            pendingCourse = CourseLink(id: id)
        } else if route == .today || route == .practice(.counters) || route == .practice(.connections) {
            // The Review reminder: what is due, or the verb list with the Today card when nothing is.
            let queue = reviewQueue
            let deck = if case let .practice(deck) = route { deck } else { queue.decks.first }
            if let deck, queue.count(deck) > 0 {
                present(afterClosing: quizWasShowing || closingSheet) { startReviews(deck) }
            } else {
                incomingRoute = .today
            }
        } else {
            incomingRoute = route
        }
    }

    var body: some View {
        Group {
            if onboarding {
                OnboardingView(
                    firstVerb: verbStore.verbs.first { $0.id == "たべる" },
                    datasets: [verbStore.verbs.levels(), verbStore.grammarPoints.levels()]
                ) { route in
                    withAnimation(.smooth) { onboarding = false }
                    incomingRoute = route
                }
            } else if verbStore.hasLocalData {
                MainTabView(
                    verbSelection: $selection, incomingRoute: $incomingRoute, onSettings: { showingSettings = true },
                    onOpenCourse: { courseLink = CourseLink(id: $0) }
                ) {
                    verbsTab
                }
            } else {
                DataLoadingView(state: verbStore.firstLaunchState) {
                    Task { await verbStore.retryFirstLaunch() }
                }
            }
        }
        .onOpenURL { open($0) }
        // `initial`: a tap that launched the app can arrive before this view exists.
        .onChange(of: reminderRouter.pendingURL, initial: true) { _, url in
            guard let url else { return }
            reminderRouter.pendingURL = nil
            open(url)
        }
        .onChange(of: sheetQuiz.linkToOpen) { _, url in
            guard let url else { return }
            sheetQuiz.linkToOpen = nil
            open(url, confirmed: true, closingSheet: true)
        }
        // Keep the next days of reminders current: the picks depend on the verbs, the levels and
        // the quiz history (weak spots, streak, whether today is practised), and when reviews are due.
        .task(id: ReminderRefresh(
            verbs: verbStore.verbs, enabled: reminderEnabled, minutes: reminderMinutes, hiddenLevels: hiddenLevelsRaw,
            study: StudyReminderSettings(
                reviewEnabled: reviewReminder, reviewMinutes: reviewMinutes,
                streakEnabled: streakReminder, streakMinutes: streakMinutes,
                kanjiEnabled: kanjiReminder, kanjiMinutes: kanjiMinutes
            ),
            answers: quizHistory.attempts.count, reviewsDue: reviewsDue, kanjiDue: kanjiDue, phase: scenePhase == .active
        )) {
            guard scenePhase == .active else { return }
            await ReminderScheduler.refresh(verbs: verbStore.verbs, attempts: quizHistory.attempts, reviewsDue: reviewsDue, kanjiDue: kanjiDue)
        }
        // The kanji widget goes through the favourites and the kanji in practice.
        .onChange(of: favouriteKanji) { WidgetCenter.shared.reloadAllTimelines() }
        .onChange(of: kanjiDue.count) { WidgetCenter.shared.reloadAllTimelines() }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let url = SpotlightIndexer.url(from: activity) { open(url) }
        }
        // Keep Spotlight in step with the data (replaces the whole index, so only when ids change).
        .task(id: verbStore.verbs.map(\.id) + verbStore.grammarPoints.map(\.id)
            + countersStore.counters.map(\.id) + countersStore.groups.map(\.id)) {
            await SpotlightIndexer.index(
                verbs: verbStore.verbs, grammarPoints: verbStore.grammarPoints,
                counters: countersStore.counters, groups: countersStore.groups
            )
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingSettings = false }
                        }
                    }
            }
        }
        // A sheet or cover closing in the same update would swallow this one.
        .task(id: pendingCourse) {
            guard let pending = pendingCourse, (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            courseLink = pending
            pendingCourse = nil
        }
        // Not over the first-run flow: the link waits for it to finish.
        .sheet(item: onboarding ? .constant(nil) : $courseLink) { link in
            if let lesson = link.lesson {
                TodayLessonSheet(lesson: lesson)
            } else {
                CourseLinkSheet(courseID: link.id)
            }
        }
        // Rebuilds only when the verb data's or the form catalogue's version changes (FormIndexCache).
        .onChange(of: verbStore.verbs, initial: true) { updateFormLookup() }
        .onChange(of: formCatalogueStore.catalogue.version) { updateFormLookup() }
        .reconcilesMyCourse()
        .environment(formLookup)
        .environment(\.linkArrivals, linkArrivals)
        .environment(sheetQuiz)
        .environment(courseUpdateHold)
        // Outside the sheets above, so the pages in them can close them.
        .environment(\.openFromSheet, OpenRouteAction { open($0.url) })
        .environment(\.furiganaEnabled, showFurigana)
        .onChange(of: furiganaStore.dictionary, initial: true) {
            furigana = furiganaStore.dictionary?.filling(DialectCatalogue.furiganaReadings)
        }
        .environment(\.furiganaDictionary, furigana)
        #if os(iOS)
        .overlay {
            if showsLaunchHandoff {
                LaunchHandoff { showsLaunchHandoff = false }
            }
        }
        #endif
        // Report a problem from any page; Settings and the review-status sheet host their own.
        .feedbackHost()
        // Outermost, so the Settings sheet and every other presentation get the palette too.
        .themedRoot()
    }

    /// The Verbs experience, including the sheets and quiz presentation chained
    /// onto it, so `MainTabView` can host it as one tab. The Settings sheet lives
    /// on the root instead, so the Grammar tab can open it too.
    @ViewBuilder
    private var verbsTab: some View {
        let queue = reviewQueue
        NavigationSplitView {
            VerbListView(
                selection: $selection,
                showGuide: $showingGuide,
                reviewsDue: queue.verbs.count,
                today: todayContent(queue),
                onToday: open(today:),
                onProgress: { showingProgress = true },
                onRandomQuiz: { topicSheetVerbs = verbStore.verbs.visible(in: LevelSettings.load()) },
                onSettings: { showingSettings = true }
            )
        } detail: {
            if let selection {
                VerbDetailView(
                    verb: selection,
                    onExamples: { examplesVerb = selection },
                    onQuiz: { topicSheetVerbs = [selection] }
                )
            } else {
                PaperEmptyState("Select a Verb").emptyDetailPage()
            }
        }
        .sheet(item: $examplesVerb) { verb in
            ExamplesView(verb: verb)
        }
        .sheet(isPresented: $showingProgress) { QuizProgressView() }
        .sheet(isPresented: topicSheetBinding, onDismiss: {
            if let pendingQuiz {
                quiz = pendingQuiz
                self.pendingQuiz = nil
            }
            if let pendingConnections {
                connectionQuestions = pendingConnections
                self.pendingConnections = nil
            }
            if let pendingSpot {
                spotQuestions = pendingSpot
                self.pendingSpot = nil
            }
            if let pendingParticles {
                particleQuestions = pendingParticles
                self.pendingParticles = nil
            }
            if let pendingVerbPairs {
                verbPairQuestions = pendingVerbPairs
                self.pendingVerbPairs = nil
            }
        }) {
            if let topicSheetVerbs {
                QuizTopicSheet(
                    verbs: topicSheetVerbs,
                    connectionPatterns: verbStore.grammarPoints.visible(in: LevelSettings.load()).filter(\.hasConnections).count,
                    spotMistakeQuestions: spotMistakeQuestions(count: .max).count,
                    particleQuestions: particleQuiz(count: .max).count,
                    verbPairQuestions: verbPairQuiz(count: .max).count,
                    weakSpotCount: { weakPairs(in: $0).count },
                    dueCount: { dueReviews(in: $0).count },
                    resumable: quizSessions.resumable(verbs: verbStore.verbs) == nil ? nil : quizSessions.session,
                    onResume: resumeQuiz,
                    onStart: { verbs, selection in
                        if case .verbPairs = selection {
                            let built = verbPairQuiz(count: quizQuestionCount)
                            pendingVerbPairs = built.isEmpty ? nil : built
                        } else if case .particles = selection {
                            let built = particleQuiz(count: quizQuestionCount)
                            pendingParticles = built.isEmpty ? nil : built
                        } else if case .spotMistake = selection {
                            let built = spotMistakeQuestions(count: quizQuestionCount)
                            pendingSpot = built.isEmpty ? nil : built
                        } else if case .connections = selection {
                            let levels = LevelSettings.load()
                            let built = buildConnectionQuestions(
                                points: verbStore.grammarPoints.visible(in: levels), verbs: verbs,
                                words: wordsStore.words.visible(in: levels), count: quizQuestionCount
                            )
                            pendingConnections = built.isEmpty ? nil : built
                        } else {
                            let questions = questions(for: selection, verbs: verbs)
                            pendingQuiz = questions.isEmpty ? nil : QuizLaunch(questions: questions, topic: QuizSessionTopic(selection))
                        }
                        self.topicSheetVerbs = nil
                    },
                    onCancel: { self.topicSheetVerbs = nil }
                )
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: quizPresentationBinding) {
            if let quiz { quizScreen(quiz) }
        }
        .fullScreenCover(isPresented: connectionPresentationBinding) {
            if let connectionQuestions { connectionScreen(connectionQuestions) }
        }
        .fullScreenCover(isPresented: spotPresentationBinding) {
            if let spotQuestions { spotScreen(spotQuestions) }
        }
        .fullScreenCover(isPresented: particlePresentationBinding) {
            if let particleQuestions { particleScreen(particleQuestions) }
        }
        .fullScreenCover(isPresented: verbPairPresentationBinding) {
            if let verbPairQuestions { verbPairScreen(verbPairQuestions) }
        }
        #else
        .sheet(isPresented: quizPresentationBinding) {
            if let quiz {
                quizScreen(quiz)
                    .frame(minWidth: 560, minHeight: 640)
            }
        }
        .sheet(isPresented: connectionPresentationBinding) {
            if let connectionQuestions {
                connectionScreen(connectionQuestions)
                    .frame(minWidth: 560, minHeight: 640)
            }
        }
        .sheet(isPresented: spotPresentationBinding) {
            if let spotQuestions {
                spotScreen(spotQuestions)
                    .frame(minWidth: 560, minHeight: 640)
            }
        }
        .sheet(isPresented: particlePresentationBinding) {
            if let particleQuestions {
                particleScreen(particleQuestions)
                    .frame(minWidth: 560, minHeight: 640)
            }
        }
        .sheet(isPresented: verbPairPresentationBinding) {
            if let verbPairQuestions {
                verbPairScreen(verbPairQuestions)
                    .frame(minWidth: 560, minHeight: 640)
            }
        }
        #endif
        .quizCover($counterQuestions) { questions in
            CounterQuizView(
                questions: questions,
                recorder: {
                    quizHistory.record($0)
                    reviews.record($0)
                },
                onDone: { counterQuestions = nil }
            )
            .leaveQuizAlert(link: $linkLeavingQuiz) { open($0, confirmed: true) }
        }
        .kanjiPracticeCover($kanjiRound)
        // A saved quiz whose verbs or forms have since changed can't be resumed.
        .onChange(of: verbStore.verbs, initial: true) {
            quizSessions.discardIfStale(verbs: verbStore.verbs)
        }
    }

    private func quizScreen(_ launch: QuizLaunch) -> some View {
        QuizView(
            questions: launch.questions, progress: launch.progress, topic: launch.topic,
            recorder: {
                quizHistory.record($0)
                reviews.record($0)
            },
            onDone: { quiz = nil }
        )
        // A quiz link during a quiz replaces it: a new identity gives the new quiz fresh state.
        .id(launch.id)
        .leaveQuizAlert(link: $linkLeavingQuiz, canResume: true) { open($0, confirmed: true) }
    }

    private func connectionScreen(_ questions: [ConnectionQuestion]) -> some View {
        ConnectionQuizView(questions: questions, recorder: {
            quizHistory.record($0)
            reviews.record($0)
        },
                           onDone: { connectionQuestions = nil })
            .leaveQuizAlert(link: $linkLeavingQuiz) { open($0, confirmed: true) }
    }

    private func spotScreen(_ questions: [SpotMistakeQuestion]) -> some View {
        SpotMistakeQuizView(questions: questions, recorder: { quizHistory.record($0) },
                            onDone: { spotQuestions = nil })
            .leaveQuizAlert(link: $linkLeavingQuiz) { open($0, confirmed: true) }
    }

    private func particleScreen(_ questions: [ParticleQuestion]) -> some View {
        ParticleQuizView(questions: questions, recorder: { quizHistory.record($0) },
                         onDone: { particleQuestions = nil })
            .leaveQuizAlert(link: $linkLeavingQuiz) { open($0, confirmed: true) }
    }

    private func verbPairScreen(_ questions: [VerbPairQuestion]) -> some View {
        VerbPairQuizView(questions: questions, recorder: { quizHistory.record($0) },
                         onDone: { verbPairQuestions = nil })
            .leaveQuizAlert(link: $linkLeavingQuiz) { open($0, confirmed: true) }
    }

    /// Verb pair questions from the transitive/intransitive pairs the level settings show.
    private func verbPairQuiz(count: Int) -> [VerbPairQuestion] {
        buildVerbPairQuestions(verbs: verbStore.verbs, levels: LevelSettings.load(), count: count)
    }

    /// Particle questions from the marked blanks of the lessons and verbs the level settings show.
    private func particleQuiz(count: Int) -> [ParticleQuestion] {
        buildParticleQuestions(
            grammar: verbStore.grammarPoints, verbs: verbStore.verbs, levels: LevelSettings.load(), count: count
        )
    }

    /// Spot the mistake questions for the levels the user has switched on, as Common mistakes shows them.
    private func spotMistakeQuestions(count: Int) -> [SpotMistakeQuestion] {
        buildSpotMistakeQuestions(
            mistakes: CommonMistakes.build(grammar: verbStore.grammarPoints, counters: countersStore.counters),
            counters: countersStore.counters, levels: LevelSettings.load(), count: count
        )
    }

    /// Picks up the saved quiz, if it still fits the data.
    private func resumeQuiz() {
        if let saved = quizSessions.session, let resumable = quizSessions.resumable(verbs: verbStore.verbs) {
            pendingQuiz = QuizLaunch(questions: resumable.questions, progress: resumable.progress, topic: saved.topic)
        }
        topicSheetVerbs = nil
    }

    /// The ranked weak (verb, form) pairs among `verbs`, skipping any whose verb or form no longer exists.
    private func weakPairs(in verbs: [Verb]) -> [(verb: Verb, form: QuizForm)] {
        let verbsByID = Dictionary(verbs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let formsByID = Dictionary(QuizForm.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return QuizProgress(attempts: quizHistory.attempts)
            .weakPairs(among: Set(verbs.map(\.id)))
            .compactMap { weak in
                guard let verb = verbsByID[weak.verb], let form = formsByID[weak.formID] else { return nil }
                return (verb, form)
            }
    }

    private func questions(for selection: QuizSelection, verbs: [Verb]) -> [QuizQuestion] {
        switch selection {
        case .topics(let topics):
            return buildQuestions(verbs: verbs, topics: topics, count: quizQuestionCount, kinds: QuizQuestionKind.verbKinds)
        case .weakSpots:
            // Takes the first N buildable pairs in rank order, then shuffles the quiz.
            return buildQuestions(pairs: weakPairs(in: verbs), among: verbs, count: quizQuestionCount, kinds: QuizQuestionKind.verbKinds).shuffled()
        case .reviews:
            // The longest waiting first, then shuffled.
            let pairs = dueReviews(in: verbs).map { (verb: $0.verb, form: $0.form) }
            return buildQuestions(pairs: pairs, among: verbs, count: quizQuestionCount, kinds: QuizQuestionKind.verbKinds).shuffled()
        case .connections, .spotMistake, .particles, .verbPairs:
            return []  // started from onStart instead
        }
    }

    private func updateFormLookup() {
        let catalogue = formCatalogueStore.catalogue
        formLookup.update(
            verbs: verbStore.verbs, verbsVersion: dataSyncStatus.status(for: .verbs).version,
            catalogue: catalogue, catalogueVersion: catalogue.version
        )
    }

    /// What is due at the visible levels, over every deck.
    private var reviewQueue: ReviewQueue {
        let levels = LevelSettings(rawValue: hiddenLevelsRaw)
        return ReviewQueue(
            cards: { reviews.cards(in: $0) }, verbs: verbStore.verbs.visible(in: levels),
            points: verbStore.grammarPoints.visible(in: levels), words: wordsStore.words.visible(in: levels),
            counters: countersStore.counters.visible(in: levels), groups: countersStore.groups,
            kanji: kanjiStore.searchIndex?.entries ?? [], now: .now
        )
    }

    /// Starts a round of what is due in a deck, the longest waiting first and no longer than a quiz.
    private func startReviews(_ deck: ReviewDeck) {
        let queue = reviewQueue
        switch deck {
        case .verbs:
            let verbs = verbStore.verbs.visible(in: LevelSettings(rawValue: hiddenLevelsRaw))
            let questions = questions(for: .reviews, verbs: verbs)
            if !questions.isEmpty { quiz = QuizLaunch(questions: questions, topic: .reviews) }
        case .counters:
            if !queue.counters.isEmpty { counterQuestions = queue.counters.prefix(quizQuestionCount).shuffled() }
        case .connections:
            if !queue.connections.isEmpty { connectionQuestions = queue.connections.prefix(quizQuestionCount).shuffled() }
        case .kanji:
            if !queue.kanji.isEmpty { kanjiRound = KanjiPracticeRound(kind: .review, entries: queue.kanji) }
        }
    }

    // MARK: Today

    private func todayContent(_ queue: ReviewQueue) -> TodayContent {
        let levels = LevelSettings(rawValue: hiddenLevelsRaw)
        let progress = TodayProgress(rawValue: todayProgressRaw)
        let course = courseStore.course.map {
            $0.orderedLessons(in: .current(
                verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: courseCatalogue
            ))
        } ?? []
        let lesson = TodayLesson.pick(
            course: course, points: verbStore.grammarPoints.visible(in: levels), progress: progress, now: .now
        )
        return TodayContent(
            reviews: queue.decks.map { TodayContent.Reviews(deck: $0, count: queue.count($0)) },
            nextDue: queue.nextDue, lesson: lesson,
            lessonOpened: lesson != nil && lesson?.id == progress.openedID(on: .now),
            verb: VerbPick.verbOfTheDay(verbs: verbStore.verbs.visible(in: levels), on: .now),
            counter: DailyPick.element(of: countersStore.counters.visible(in: levels), on: .now)
        )
    }

    private func open(today action: TodayAction) {
        switch action {
        case .reviews:
            if let deck = reviewQueue.decks.first { startReviews(deck) }
        case let .lesson(lesson):
            var progress = TodayProgress(rawValue: todayProgressRaw)
            progress.open(lesson)
            todayProgressRaw = progress.rawValue
            switch lesson {
            case let .course(lesson): courseLink = CourseLink(id: "", lesson: lesson.id)
            case let .grammar(point): incomingRoute = .grammar(point.id)
            }
        case let .verb(verb): incomingRoute = .verb(verb.id)
        case let .counter(counter): incomingRoute = .counter(counter.id)
        }
    }

    private func dueReviews(in verbs: [Verb]) -> [VerbReview] {
        VerbReview.reviews(reviews.cards(in: .verbs), among: verbs).due(at: .now)
    }

    /// When each quiz review is due, for the Review reminder.
    private var reviewsDue: [Date] { reviewQueue.quizDue }

    /// When each practised kanji is due, for its reminder.
    private var kanjiDue: [Date] { reviews.cards(in: .kanji).map(\.due) }

    private var topicSheetBinding: Binding<Bool> {
        Binding(
            get: { topicSheetVerbs != nil },
            set: { isPresented in if !isPresented { topicSheetVerbs = nil } }
        )
    }

    private var connectionPresentationBinding: Binding<Bool> {
        Binding(
            get: { connectionQuestions != nil },
            set: { isPresented in if !isPresented { connectionQuestions = nil } }
        )
    }

    private var verbPairPresentationBinding: Binding<Bool> {
        Binding(
            get: { verbPairQuestions != nil },
            set: { isPresented in if !isPresented { verbPairQuestions = nil } }
        )
    }

    private var particlePresentationBinding: Binding<Bool> {
        Binding(
            get: { particleQuestions != nil },
            set: { isPresented in if !isPresented { particleQuestions = nil } }
        )
    }

    private var spotPresentationBinding: Binding<Bool> {
        Binding(
            get: { spotQuestions != nil },
            set: { isPresented in if !isPresented { spotQuestions = nil } }
        )
    }

    private var quizPresentationBinding: Binding<Bool> {
        Binding(
            get: { quiz != nil },
            set: { isPresented in if !isPresented { quiz = nil } }
        )
    }
}

/// The course a `kotobako://course/<id>` link names, or the My course lesson the Today card opens.
private struct CourseLink: Identifiable, Equatable {
    let id: String
    var lesson: UUID?
}

/// A verb quiz to present: new, or resumed from a saved `QuizSession` with its progress.
private struct QuizLaunch {
    let id = UUID()
    var questions: [QuizQuestion]
    var progress: QuizProgressState?
    var topic: QuizSessionTopic
}

/// Everything that changes which reminders should exist; `.task(id:)` reruns when it changes.
private struct ReminderRefresh: Equatable {
    var verbs: [Verb]
    var enabled: Bool
    var minutes: Int
    var hiddenLevels: String
    var study: StudyReminderSettings
    var answers: Int
    var reviewsDue: [Date]
    var kanjiDue: [Date]
    var phase: Bool
}
