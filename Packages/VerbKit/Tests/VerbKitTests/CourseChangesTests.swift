import XCTest
@testable import VerbKit

/// A started course that changes or is withdrawn: what changed, acknowledging it, and the lessons that
/// become the learner's own.
final class CourseChangesTests: XCTestCase {
    private let id = "c7k2mq"
    private let kenji = CourseCredit(name: "Kenji", role: .teacher)
    private let textbooks = [Textbook(id: "genki-1", title: "Genki I", lessons: 12)]

    private func g(_ id: String) -> ItemRef { .grammar(id) }
    private func v(_ id: String) -> ItemRef { ItemRef(kind: .verb, id: id) }

    private func point(_ id: String, _ lessons: [Int] = []) -> GrammarPoint {
        GrammarPoint(id: id, title: id, summary: "", usages: [], attachment: [], conjugations: [], pitfalls: [], related: [],
                     taughtIn: lessons.map { LessonRef(book: "genki-1", lesson: $0, reviewed: true) })
    }

    private var points: [GrammarPoint] { [point("masu", [3]), point("node"), point("hou"), point("kara")] }

    private func verb(_ dict: String) -> Verb {
        Verb(type: .ru, label: "", dict: dict, kanji: nil, meaning: "m", description: "",
             forms: VerbForms(masuPos: "", masuNeg: "", masuPast: "", masuPastNeg: "", te: "", shortPos: "",
                              shortNeg: "", shortPast: "", shortPastNeg: ""), examples: [])
    }

    private var known: KnownItems {
        KnownItems(verbs: ["顔を洗う", "勉強する", "宿題", "売る", "買う", "起きる"].map(verb), grammar: points)
    }

    private func lesson(_ id: String, _ title: String, _ items: [ItemRef]) -> CatalogueLesson {
        CatalogueLesson(id: id, title: title, goal: "Goal of \(title)", note: "Note", items: items)
    }

    private func course(_ revision: Int, _ lessons: [CatalogueLesson], id: String? = nil) -> CatalogueCourse {
        CatalogueCourse(id: id ?? self.id, revision: revision, since: "2026-11-10", title: "Everyday", summary: "S",
                        levels: [.n5], author: kenji, lessons: lessons)
    }

    private func ctx(_ catalogue: [CatalogueCourse], withdrawn: Set<String> = []) -> CourseContext {
        CourseContext(points: points, textbooks: textbooks, catalogue: catalogue, withdrawn: withdrawn, known: known)
    }

    private func source(_ lesson: String) -> LessonSource { .course(CourseLessonKey(course: id, lesson: lesson)) }

    private func lessonID(_ lesson: String) -> UUID { MyCourse.lessonID(for: source(lesson)) }

    private var morning: CatalogueLesson { lesson("l00001", "Morning", [v("起きる"), g("node")]) }
    private var shopping: CatalogueLesson { lesson("l00005", "Shopping", [v("買う"), v("売る")]) }
    private var evening: CatalogueLesson { lesson("l00011", "Evening", [g("hou")]) }

    private func with(_ lesson: CatalogueLesson, title: String? = nil, _ items: [ItemRef]) -> CatalogueLesson {
        var changed = lesson
        changed.title = title ?? lesson.title
        changed.items = items
        return changed
    }

    // MARK: Diff

    /// The approved board's example.
    func testDiffFindsAddedRemovedRenamedAndNewLessons() {
        let study = lesson("l00003", "Study", [g("kara")])
        let old = lesson("l00007", "Old", [g("kara")])
        let gone = lesson("l00009", "Gone", [g("kara")])
        let seen = course(1, [morning, study, shopping, old, gone])
        let current = course(2, [
            with(morning, [v("起きる"), v("顔を洗う"), g("node")]), with(study, [g("kara"), v("勉強する"), v("宿題")]),
            with(shopping, [v("買う")]), with(old, title: "Renamed", old.items), evening,
        ])
        let changes = CourseChanges.between(seen: seen, current: current)
        XCTAssertEqual(changes.newLessons, [evening])
        XCTAssertEqual(changes.removedLessons, [gone])
        XCTAssertEqual(changes.changed, [
            LessonChange(lessonID: "l00001", title: "Morning", added: [v("顔を洗う")], removed: [], renamed: false),
            LessonChange(lessonID: "l00003", title: "Study", added: [v("勉強する"), v("宿題")], removed: [], renamed: false),
            LessonChange(lessonID: "l00005", title: "Shopping", added: [], removed: [v("売る")], renamed: false),
            LessonChange(lessonID: "l00007", title: "Renamed", added: [], removed: [], renamed: true),
        ])
        XCTAssertFalse(changes.isEmpty)
    }

    func testGoalNoteAndOrderAloneAreNotAChange() {
        var reworded = with(morning, morning.items.reversed())
        reworded.goal = "Another goal"
        reworded.note = nil
        XCTAssertTrue(CourseChanges.between(seen: course(1, [morning, shopping]), current: course(2, [shopping, reworded])).isEmpty)
        let mine = MyCourse.starting(course: course(1, [morning, shopping]))
        XCTAssertTrue(mine.pendingUpdates(in: ctx([course(2, [shopping, reworded])])).isEmpty)
    }

    // MARK: Pending updates

    func testSameRevisionNoUpdate() {
        let mine = MyCourse.starting(course: course(1, [morning]))
        XCTAssertTrue(mine.pendingUpdates(in: ctx([course(1, [morning, evening])])).isEmpty)
        XCTAssertTrue(mine.pendingUpdates(in: ctx([])).isEmpty)
        XCTAssertTrue(MyCourse().pendingUpdates(in: ctx([course(2, [morning])])).isEmpty)
    }

    func testAnUpdateCountsOnlyItemsInTheData() {
        let mine = MyCourse.starting(course: course(1, [morning, shopping]))
        let updated = course(2, [with(morning, morning.items + [v("unknown")]), with(shopping, shopping.items + [g("kara"), g("gone")])])
        let updates = mine.pendingUpdates(in: ctx([updated]))
        XCTAssertEqual(updates.map(\.course), [updated])
        XCTAssertEqual(updates.first?.changes.changed, [
            LessonChange(lessonID: "l00005", title: "Shopping", added: [g("kara")], removed: [], renamed: false),
        ])
    }

    func testDeletedLessonsAreLeftOutOfAnUpdate() {
        let start = course(1, [morning, shopping])
        var mine = MyCourse.starting(course: start)
        mine.deleteLesson(lessonID("l00001"), in: ctx([start]))
        mine.deleteLesson(lessonID("l00005"), in: ctx([start]))
        let updated = ctx([course(2, [with(morning, [g("node")]), evening])])
        XCTAssertEqual(mine.pendingUpdates(in: updated).first?.changes,
                       CourseChanges(newLessons: [evening], changed: [], removedLessons: []))
        mine.deleteLesson(lessonID("l00011"), in: updated)
        XCTAssertTrue(mine.pendingUpdates(in: updated).isEmpty)
    }

    func testAcknowledgeClearsNotice() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        let updated = course(2, [with(morning, morning.items + [g("kara")]), evening])
        let context = ctx([updated])
        mine.reconcile(in: context)
        XCTAssertEqual(mine.pendingUpdates(in: context).count, 1, "reconcile alone must not acknowledge")
        mine.acknowledge(id, in: context)
        XCTAssertEqual(mine.seen[id], updated)
        XCTAssertEqual(mine.latest[id], updated)
        XCTAssertTrue(mine.pendingUpdates(in: context).isEmpty)
        XCTAssertNil(mine.marker(for: mine.resolved(in: context)[0], in: context))
    }

    func testAcknowledgeKeepsALessonTheLearnerEditedAndTheAuthorRemoved() {
        var mine = MyCourse.starting(course: course(1, [morning, shopping]))
        mine.rename(lessonID("l00001"), to: "Mine", in: ctx([]))
        let context = ctx([course(2, [shopping])])
        mine.acknowledge(id, in: context)
        XCTAssertEqual(mine.resolved(in: context).map(\.name), ["Mine", "Shopping"])
        XCTAssertNil(mine.lessons[0].source)
        XCTAssertEqual(mine.lessons[0].added, morning.items)
    }

    func testAcknowledgingAnUnknownOrUnofferedCourseDoesNothing() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        let before = mine
        mine.acknowledge(id, in: ctx([]))
        mine.acknowledge("zzzzzz", in: ctx([course(1, [morning], id: "zzzzzz")]))
        XCTAssertEqual(mine, before)
    }

    // MARK: Markers

    func testDoneLessonCountsNewSinceDone() {
        var mine = MyCourse.starting(course: course(1, [morning, shopping]))
        mine.setDone(true, lesson: lessonID("l00001"), in: ctx([]))
        let context = ctx([course(2, [with(morning, morning.items + [g("kara")]),
                                      with(shopping, shopping.items + [g("kara"), g("hou")]), evening])])
        let lessons = mine.resolved(in: context)
        XCTAssertTrue(lessons[0].isDone)
        XCTAssertEqual(lessons.map { mine.marker(for: $0, in: context) }, [
            .updated(addedSinceDone: 1, addedCount: 1, learnerKeptRemoved: 0),
            .updated(addedSinceDone: 0, addedCount: 2, learnerKeptRemoved: 0),
            .new,
        ])
    }

    func testMarkerCountsWhatTheLearnerAddedOrTookOutThemselves() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        let lesson = lessonID("l00001")
        mine.add(g("kara"), to: lesson, in: ctx([course(1, [morning])]))
        // The author adds kara too, and hou, which the learner takes out before looking at the update.
        let grown = ctx([course(2, [with(morning, morning.items + [g("kara"), g("hou"), v("宿題")])])])
        mine.remove(g("hou"), from: lesson, in: grown)
        XCTAssertEqual(mine.marker(for: mine.resolved(in: grown)[0], in: grown),
                       .updated(addedSinceDone: 0, addedCount: 1, learnerKeptRemoved: 0))
        // Then the author takes kara out again; the learner's own stays.
        mine.acknowledge(id, in: grown)
        let shrunk = ctx([course(3, [with(morning, morning.items)])])
        XCTAssertEqual(mine.marker(for: mine.resolved(in: shrunk)[0], in: shrunk),
                       .updated(addedSinceDone: 0, addedCount: 0, learnerKeptRemoved: 1))
        XCTAssertTrue(mine.resolved(in: shrunk)[0].items.contains(g("kara")))
    }

    func testRenamedLessonIsMarkedAndUnchangedOrOwnOnesAreNot() {
        var mine = MyCourse.starting(course: course(1, [morning, shopping]))
        _ = mine.addLesson(named: "Mine")
        let context = ctx([course(2, [with(morning, title: "Waking up", morning.items), shopping])])
        XCTAssertEqual(mine.resolved(in: context).map { mine.marker(for: $0, in: context) },
                       [.updated(addedSinceDone: 0, addedCount: 0, learnerKeptRemoved: 0), nil, nil])
    }

    func testMarkersFromUpdatesComputedOnceMatchTheSingleLookups() {
        var mine = MyCourse.starting(course: course(1, [morning, shopping]))
        _ = mine.addLesson(named: "Mine")
        let context = ctx([course(2, [with(morning, morning.items + [g("kara")]), shopping, evening])])
        let updates = mine.pendingUpdates(in: context)
        let lessons = mine.resolved(in: context)
        XCTAssertEqual(lessons.map { mine.marker(for: $0, updates: updates) }, lessons.map { mine.marker(for: $0, in: context) })
        XCTAssertEqual(lessons.map { mine.marker(for: $0, updates: updates) },
                       [.updated(addedSinceDone: 0, addedCount: 1, learnerKeptRemoved: 0), nil, nil, .new])
    }

    func testKeptItemsAreTheRemovedOnesTheLearnerHadAdded() {
        var mine = MyCourse.starting(course: course(1, [morning, shopping]))
        mine.add(g("kara"), to: lessonID("l00001"), in: ctx([]))
        let change = LessonChange(lessonID: "l00001", title: "Morning", added: [], removed: [g("node"), g("kara")], renamed: false)
        XCTAssertEqual(mine.keptItems(of: change, in: id), [g("kara")])
        XCTAssertEqual(mine.keptItems(of: change, in: "zzzzzz"), [])
    }

    // MARK: Adding a course again

    /// The bundled file after the saved one was lost must not bring an old revision back.
    func testAddingAnOlderRevisionKeepsTheNewestCopy() {
        let newest = course(3, [morning, evening])
        var mine = MyCourse.starting(course: newest)
        let old = course(1, [morning, shopping])
        for lesson in ["l00001", "l00011"] { mine.deleteLesson(lessonID(lesson), in: ctx([newest])) }
        mine.addCourse(old, in: ctx([old]))
        XCTAssertEqual(mine.seen[id], newest)
        XCTAssertEqual(mine.latest[id], newest)
        XCTAssertEqual(mine.lessons.map(\.source), [source("l00001"), source("l00011")])
        let newer = course(4, [morning])
        mine.addCourse(newer, in: ctx([newer]))
        XCTAssertEqual(mine.latest[id], newer)
    }

    // MARK: Titles

    func testACoursesTitleOutlivesItsWithdrawalAndTheNotice() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        XCTAssertEqual(mine.knownTitle(ofCourse: id), "Everyday")
        mine.reconcile(in: ctx([], withdrawn: [id]))
        XCTAssertEqual(mine.knownTitle(ofCourse: id), "Everyday")
        mine.dismissWithdrawnNotice(id)
        XCTAssertEqual(mine.knownTitle(ofCourse: id), "Everyday")
        XCTAssertNil(mine.knownTitle(ofCourse: "zzzzzz"))
    }

    // MARK: Withdrawal

    func testWithdrawnCourseBecomesOwnLessons() {
        let start = course(1, [morning, shopping])
        var mine = MyCourse.starting(course: start)
        let custom = mine.addLesson(named: "Mine")
        mine.rename(lessonID("l00005"), to: "At the shop", in: ctx([start]))
        mine.add(g("kara"), to: lessonID("l00005"), in: ctx([start]))
        mine.setOrder([g("kara")], in: lessonID("l00005"), in: ctx([start]))
        mine.setDone(true, lesson: lessonID("l00001"), in: ctx([start]))
        let gone = ctx([], withdrawn: [id])
        XCTAssertEqual(mine.withdrawnToConvert(in: gone), [id])
        XCTAssertEqual(mine.convertWithdrawn(in: gone), ["Everyday"])

        let lessons = mine.resolved(in: gone)
        XCTAssertEqual(lessons.map(\.id), [lessonID("l00001"), lessonID("l00005"), custom])
        XCTAssertEqual(lessons.map(\.name), ["Morning", "At the shop", "Mine"])
        XCTAssertEqual(lessons[0].items, morning.items)
        XCTAssertEqual(lessons[1].items, [g("kara"), v("買う"), v("売る")])
        XCTAssertEqual(lessons.map(\.isDone), [true, false, false])
        XCTAssertEqual(mine.done, [.own(lessonID("l00001"))])
        XCTAssertTrue(lessons.allSatisfy { $0.source == nil && $0.goal == nil && $0.note == nil && !$0.isEdited })
        let origin = CourseOrigin(course: id, title: "Everyday", author: kenji)
        XCTAssertEqual(lessons.map(\.origin), [origin, origin, nil])
        XCTAssertEqual(mine.lessons[1].removed, [])
        XCTAssertEqual(mine.lessons[1].order, [])
        XCTAssertEqual(mine.courseIDs, [])
        XCTAssertEqual(mine.seen, [:])
        XCTAssertEqual(mine.latest, [:])
        XCTAssertEqual(mine.startedOn, [:])
        XCTAssertEqual(mine.withdrawnNotices, [WithdrawnCourseNotice(courseID: id, title: "Everyday", lessonCount: 2)])
    }

    /// Absent isn't withdrawn: the file may not have loaded.
    func testACourseMissingFromTheCatalogueIsNotConverted() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        mine.rename(lessonID("l00001"), to: "Mine", in: ctx([]))
        let before = mine
        mine.reconcile(in: ctx([]))
        mine.reconcile(in: ctx([], withdrawn: ["zzzzzz"]))
        XCTAssertEqual(mine, before)
    }

    func testConversionRunsOnce() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        let gone = ctx([], withdrawn: [id])
        mine.reconcile(in: gone)
        let once = mine
        XCTAssertEqual(mine.convertWithdrawn(in: gone), [])
        mine.reconcile(in: gone)
        XCTAssertEqual(mine, once)
        mine.dismissWithdrawnNotice(id)
        XCTAssertEqual(mine.withdrawnNotices, [])
        mine.reconcile(in: gone)
        XCTAssertEqual(mine.withdrawnNotices, [])
    }

    func testWithdrawnWithoutSeenCopyKeepsEditsOnly() {
        var mine = MyCourse(courseIDs: [id], lessons: [
            CourseLessonEdit(id: lessonID("l00001"), name: "Morning", source: source("l00001"), added: [g("kara")], removed: [g("node")]),
        ])
        mine.reconcile(in: ctx([], withdrawn: [id]))
        XCTAssertEqual(mine.lessons, [CourseLessonEdit(id: lessonID("l00001"), name: "Morning", added: [g("kara")])])
        XCTAssertEqual(mine.courseIDs, [])
    }

    /// A revision the learner never tapped OK on isn't lost.
    func testWithdrawalKeepsTheNewestAppliedRevisionAndPendingLessonsInTheirPlace() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        let grown = course(2, [with(morning, morning.items + [g("kara")]), evening])
        mine.reconcile(in: ctx([grown]))
        XCTAssertEqual(mine.latest[id], grown)
        XCTAssertEqual(mine.seen[id]?.revision, 1)
        mine.addBook("genki-1", in: ctx([]))
        mine.reconcile(in: ctx([], withdrawn: [id]))
        let lessons = mine.resolved(in: ctx([]))
        XCTAssertEqual(lessons.map(\.name), ["Morning", "Evening", "Genki I · Lesson 3"])
        XCTAssertEqual(lessons[0].items, morning.items + [g("kara")])
        XCTAssertEqual(lessons[1].items, evening.items)
        XCTAssertEqual(mine.withdrawnNotices.first?.lessonCount, 2)
    }

    func testWithdrawalMaterialisesALessonNotStoredYet() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        mine.reconcile(in: ctx([course(2, [morning, evening])]))
        XCTAssertEqual(mine.lessons.count, 1)
        mine.reconcile(in: ctx([], withdrawn: [id]))
        XCTAssertEqual(mine.lessons.map(\.name), ["Morning", "Evening"])
        XCTAssertEqual(mine.lessons.map(\.source), [nil, nil])
    }

    func testWithdrawalLeavesDeletedLessonsDeletedAndAnEmptyCourseWithoutANotice() {
        let start = ctx([course(1, [morning, shopping])])
        var mine = MyCourse.starting(course: course(1, [morning, shopping]))
        mine.deleteLesson(lessonID("l00001"), in: start)
        var one = mine
        one.reconcile(in: ctx([], withdrawn: [id]))
        XCTAssertEqual(one.lessons.map(\.name), ["Shopping"])
        mine.deleteLesson(lessonID("l00005"), in: start)
        XCTAssertEqual(mine.convertWithdrawn(in: ctx([], withdrawn: [id])), [])
        XCTAssertEqual(mine.withdrawnNotices, [])
        XCTAssertEqual(mine.lessons, [])
        XCTAssertEqual(mine.courseIDs, [])
    }

    func testConversionKeepsItemsTheDataDoesNotHaveYet() {
        var mine = MyCourse.starting(course: course(1, [with(morning, [v("unknown"), g("node")])]))
        mine.reconcile(in: ctx([], withdrawn: [id]))
        XCTAssertEqual(mine.lessons[0].added, [v("unknown"), g("node")])
        XCTAssertEqual(mine.resolved(in: ctx([]))[0].items, [g("node")])
    }

    // MARK: Lessons the author removed

    func testRemovedCourseLessonWithEditsBecomesOwn() {
        let start = course(1, [morning, shopping, evening])
        var mine = MyCourse.starting(course: start)
        mine.remove(v("売る"), from: lessonID("l00005"), in: ctx([start]))
        mine.setDone(true, lesson: lessonID("l00011"), in: ctx([start]))
        let context = ctx([course(2, [morning])])
        mine.convertRemovedLessons(in: context)
        let lessons = mine.resolved(in: context)
        XCTAssertEqual(lessons.map(\.name), ["Morning", "Shopping", "Evening"])
        XCTAssertEqual(lessons.map(\.source), [source("l00001"), nil, nil])
        XCTAssertEqual(lessons.map(\.isDone), [false, false, true])
        XCTAssertEqual(lessons[1].items, [v("買う")])
        XCTAssertEqual(lessons[2].origin?.title, "Everyday")
        XCTAssertEqual(mine.courseIDs, [id])
        XCTAssertEqual(mine.withdrawnNotices, [])
        XCTAssertEqual(mine.pendingUpdates(in: context).first?.changes.removedLessons, [shopping, evening])
        XCTAssertTrue(mine.keepsRemovedLesson("l00005", of: id))
        XCTAssertFalse(mine.keepsRemovedLesson("l00001", of: id))
    }

    func testRemovedCourseLessonUntouchedDisappears() {
        let start = course(1, [morning, shopping])
        var mine = MyCourse.starting(course: start)
        // Undone edits, and a stored name equal to the title, aren't edits.
        mine.rename(lessonID("l00005"), to: "Shopping", in: ctx([start]))
        mine.setOrder(shopping.items, in: lessonID("l00005"), in: ctx([start]))
        let context = ctx([course(2, [morning])])
        mine.reconcile(in: context)
        XCTAssertEqual(mine.lessons.map(\.source), [source("l00001")])
        XCTAssertFalse(mine.keepsRemovedLesson("l00005", of: id))
    }

    /// The author added the learner's item too, so the lesson looks unedited; it was still the learner's pick.
    func testARemovedLessonWithAnItemTheLearnerAddedIsKept() {
        let start = course(1, [morning, shopping])
        var mine = MyCourse.starting(course: start)
        mine.add(g("kara"), to: lessonID("l00005"), in: ctx([start]))
        mine.reconcile(in: ctx([course(2, [morning, with(shopping, shopping.items + [g("kara")])])]))
        mine.reconcile(in: ctx([course(3, [morning])]))
        XCTAssertTrue(mine.keepsRemovedLesson("l00005", of: id))
        XCTAssertEqual(mine.lessons.last?.added, shopping.items + [g("kara")])
    }

    /// Marking a lesson done doesn't store it, but it still counts as the learner's when it goes.
    func testADoneLessonThatWasNeverStoredIsKeptWhenTheAuthorRemovesIt() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        let grown = ctx([course(2, [morning, evening, shopping])])
        mine.reconcile(in: grown)
        mine.setDone(true, lesson: lessonID("l00011"), in: grown)
        let context = ctx([course(3, [morning])])
        XCTAssertEqual(mine.resolved(in: context).map(\.name), ["Morning", "Evening"])
        mine.reconcile(in: context)
        XCTAssertEqual(mine.resolved(in: context).map(\.name), ["Morning", "Evening"])
        XCTAssertEqual(mine.lessons.last?.source, nil)
        XCTAssertEqual(mine.done, [.own(lessonID("l00011"))])
    }

    /// A smaller, older catalogue (the bundled file, after the saved one was lost) removes nothing.
    func testAnOlderCatalogueRemovesNothing() {
        var mine = MyCourse.starting(course: course(2, [morning, evening]))
        mine.rename(lessonID("l00011"), to: "Mine", in: ctx([]))
        let before = mine
        mine.reconcile(in: ctx([course(1, [morning])]))
        mine.acknowledge(id, in: ctx([course(1, [morning])]))
        XCTAssertEqual(mine, before)
    }

    /// Such a catalogue shows no update either: acknowledging it would do nothing.
    func testACatalogueOlderThanTheNewestCopyShowsNoUpdate() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        mine.reconcile(in: ctx([course(3, [morning, evening])]))
        XCTAssertTrue(mine.pendingUpdates(in: ctx([course(2, [morning, shopping])])).isEmpty)
        XCTAssertEqual(mine.pendingUpdates(in: ctx([course(3, [morning, evening])])).count, 1)
    }

    /// The converted lesson keeps its id, so the course's lesson needs another when it comes back.
    func testALessonThatComesBackDoesNotShareAnIDWithTheConvertedOne() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        mine.reconcile(in: ctx([], withdrawn: [id]))
        let back = ctx([course(2, [morning, evening])])
        mine.addCourse(course(2, [morning]), in: back)
        let lessons = mine.resolved(in: back)
        XCTAssertEqual(lessons.map(\.name), ["Morning", "Morning", "Evening"])
        XCTAssertEqual(Set(lessons.map(\.id)).count, 3)

        var pending = MyCourse.starting(course: course(1, [morning, evening]))
        pending.setDone(true, lesson: lessonID("l00011"), in: back)
        pending.reconcile(in: ctx([course(2, [morning])]))
        let returned = pending.resolved(in: ctx([course(3, [morning, evening])]))
        XCTAssertEqual(returned.map(\.isDone), [false, true, false])
        XCTAssertEqual(Set(returned.map(\.id)).count, 3)
    }

    // MARK: Stored value

    func testStartDateIsSetAndSurvivesEncoding() throws {
        let day = Date(timeIntervalSince1970: 1_794_000_000)
        var mine = MyCourse.starting(course: course(1, [morning]), on: day)
        XCTAssertEqual(mine.startedOn, [id: WordBankDates.day(day)])
        let later = day.addingTimeInterval(3 * 86_400)
        mine.addCourse(course(1, [evening], id: "d8k2mq"), in: ctx([]), on: later)
        XCTAssertEqual(mine.startedOn, [id: WordBankDates.day(day), "d8k2mq": WordBankDates.day(later)])
        XCTAssertEqual(mine.latest.keys.sorted(), [id, "d8k2mq"])
        let data = try JSONEncoder().encode(mine)
        XCTAssertEqual(try JSONDecoder().decode(MyCourse.self, from: data), mine)
    }

    func testConvertedLessonsAndNoticesSurviveEncoding() throws {
        var mine = MyCourse.starting(course: course(1, [morning]))
        mine.reconcile(in: ctx([], withdrawn: [id]))
        let decoded = try JSONDecoder().decode(MyCourse.self, from: JSONEncoder().encode(mine))
        XCTAssertEqual(decoded, mine)
        XCTAssertEqual(decoded.lessons[0].origin?.author, kenji)
        XCTAssertEqual(decoded.withdrawnNotices.count, 1)
    }

    /// A My course stored before these fields existed still loads, and falls back to `seen`.
    func testAStoredCourseWithoutTheNewFieldsLoads() throws {
        let data = try JSONEncoder().encode(MyCourse.starting(course: course(1, [morning])))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["latest", "startedOn", "withdrawnNotices"] {
            XCTAssertNotNil(object.removeValue(forKey: key))
        }
        var mine = try JSONDecoder().decode(MyCourse.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(mine.latest, [:])
        XCTAssertEqual(mine.startedOn, [:])
        XCTAssertEqual(mine.withdrawnNotices, [])
        mine.reconcile(in: ctx([], withdrawn: [id]))
        XCTAssertEqual(mine.lessons[0].added, morning.items)
    }

    // MARK: Finished on a revision

    func testALessonFinishedAfterTheUpdateHasNothingNewSince() {
        let start = course(1, [morning, shopping])
        var mine = MyCourse.starting(course: start)
        mine.setDone(true, lesson: lessonID("l00001"), in: ctx([start]))
        XCTAssertEqual(mine.doneRevision, [.source(source("l00001")): 1])
        let updated = ctx([course(2, [with(morning, morning.items + [g("kara")]), with(shopping, title: "Shops", [v("買う"), g("kara")])])])
        mine.reconcile(in: updated)
        func marker(_ i: Int) -> LessonMarker? { mine.marker(for: mine.resolved(in: updated)[i], in: updated) }
        XCTAssertEqual(marker(0), .updated(addedSinceDone: 1, addedCount: 1, learnerKeptRemoved: 0))

        // Done on the old revision, undone, and done again on the new one.
        mine.setDone(false, lesson: lessonID("l00001"), in: updated)
        XCTAssertEqual(mine.doneRevision, [:])
        XCTAssertEqual(marker(0), .updated(addedSinceDone: 0, addedCount: 1, learnerKeptRemoved: 0))
        mine.setDone(true, lesson: lessonID("l00001"), in: updated)
        XCTAssertEqual(mine.doneRevision, [.source(source("l00001")): 2])
        XCTAssertNil(marker(0))

        // A new name and a taken out item still mark it, without counting what was added.
        mine.setDone(true, lesson: lessonID("l00005"), in: updated)
        XCTAssertEqual(marker(1), .updated(addedSinceDone: 0, addedCount: 0, learnerKeptRemoved: 0))

        // The next update is newer than what was finished.
        let next = ctx([course(3, [with(morning, morning.items + [g("kara"), g("hou")]), shopping])])
        mine.acknowledge(id, in: updated)
        mine.reconcile(in: next)
        XCTAssertEqual(mine.marker(for: mine.resolved(in: next)[0], in: next),
                       .updated(addedSinceDone: 1, addedCount: 1, learnerKeptRemoved: 0))
    }

    func testTheFinishedRevisionGoesWithADeletedOrConvertedLessonAndIsOnlyForCourses() {
        let start = ctx([course(1, [morning, shopping, evening])])
        var mine = MyCourse.starting(course: course(1, [morning, shopping, evening]))
        let own = mine.addLesson(named: "Mine")
        for lesson in ["l00001", "l00005", "l00011"].map(lessonID) + [own] { mine.setDone(true, lesson: lesson, in: start) }
        XCTAssertEqual(mine.doneRevision.count, 3)
        mine.deleteLesson(lessonID("l00001"), in: start)
        XCTAssertEqual(mine.doneRevision.count, 2)
        mine.reconcile(in: ctx([course(2, [morning, evening])]))
        XCTAssertEqual(mine.doneRevision, [.source(source("l00011")): 1])
        mine.reconcile(in: ctx([], withdrawn: [id]))
        XCTAssertEqual(mine.doneRevision, [:])
        XCTAssertEqual(mine.done.count, 3)
    }

    func testTheFinishedRevisionSurvivesEncodingAndMayBeMissing() throws {
        let start = ctx([course(1, [morning])])
        var mine = MyCourse.starting(course: course(1, [morning]))
        mine.setDone(true, lesson: lessonID("l00001"), in: start)
        let data = try JSONEncoder().encode(mine)
        XCTAssertEqual(try JSONDecoder().decode(MyCourse.self, from: data), mine)

        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(object.removeValue(forKey: "doneRevision"))
        let old = try JSONDecoder().decode(MyCourse.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(old.doneRevision, [:])
        let updated = ctx([course(2, [with(morning, morning.items + [g("kara")])])])
        XCTAssertEqual(old.marker(for: old.resolved(in: updated)[0], in: updated),
                       .updated(addedSinceDone: 1, addedCount: 1, learnerKeptRemoved: 0))
    }

    // MARK: An open lesson

    /// Evening came with an update, is opened, and a second update takes it out before "Mark done".
    func testAnOpenedLessonTheAuthorRemovesMeanwhileCanStillBeMarkedDone() {
        var mine = MyCourse.starting(course: course(1, [morning]))
        let second = ctx([course(2, [morning, evening])])
        mine.reconcile(in: second)
        XCTAssertEqual(mine.lessons.count, 1)
        mine.keepLesson(lessonID("l00011"), in: second)
        XCTAssertEqual(mine.lessons.map(\.source), [source("l00001"), source("l00011")])
        let third = ctx([course(3, [morning])])
        var untouched = mine
        mine.setDone(true, lesson: lessonID("l00011"), in: third)
        XCTAssertEqual(mine.resolved(in: third).map(\.isDone), [false, true])
        mine.reconcile(in: third)
        XCTAssertEqual(mine.resolved(in: third).map(\.name), ["Morning", "Evening"])
        XCTAssertEqual(mine.done, [.own(lessonID("l00011"))])
        // Only looked at: it goes, as it would have.
        untouched.reconcile(in: third)
        XCTAssertEqual(untouched.resolved(in: third).map(\.name), ["Morning"])
    }

    func testOnlyCourseLessonsAreKeptByOpeningThem() {
        var mine = MyCourse(baseBookIDs: ["genki-1"])
        let context = ctx([])
        mine.keepLesson(mine.resolved(in: context)[0].id, in: context)
        mine.keepLesson(UUID(), in: context)
        XCTAssertEqual(mine.lessons, [])
    }

    // MARK: Known to be withdrawn

    func testOnlyAConvertedCourseWasWithdrawn() {
        let start = course(1, [morning, shopping])
        var mine = MyCourse.starting(course: start)
        XCTAssertFalse(mine.wasWithdrawn(id), "followed, only not in the catalogue")
        // A converted lesson of a course still followed says nothing about the course.
        mine.setDone(true, lesson: lessonID("l00005"), in: ctx([start]))
        mine.reconcile(in: ctx([course(2, [morning])]))
        XCTAssertEqual(mine.lessons.compactMap(\.origin?.course), [id])
        XCTAssertFalse(mine.wasWithdrawn(id))
        mine.reconcile(in: ctx([], withdrawn: [id]))
        XCTAssertTrue(mine.wasWithdrawn(id))
        mine.dismissWithdrawnNotice(id)
        XCTAssertTrue(mine.wasWithdrawn(id))
        XCTAssertFalse(mine.wasWithdrawn("d8k2mq"))
    }

    // MARK: Groups

    func testLessonGroupsFollowFirstAppearanceWithOwnLessonsLast() {
        var mine = MyCourse()
        let custom = mine.addLesson(named: "Mine")
        mine.addCourse(course(1, [morning]), in: ctx([]))
        mine.addBook("genki-1", in: ctx([]))
        // Arrives after the book's lesson, but belongs with its course.
        let context = ctx([course(2, [morning, evening])])
        XCTAssertEqual(mine.resolved(in: context).map(\.name), ["Mine", "Morning", "Genki I · Lesson 3", "Evening"])
        let groups = mine.lessonGroups(in: context)
        XCTAssertEqual(groups.map(\.kind), [.course(id), .textbook("genki-1"), .own])
        XCTAssertEqual(groups.map { $0.lessons.map(\.name) }, [["Morning", "Evening"], ["Genki I · Lesson 3"], ["Mine"]])
        XCTAssertEqual(mine.orderedLessons(in: context).map(\.name), ["Morning", "Evening", "Genki I · Lesson 3", "Mine"])
        XCTAssertEqual(mine.orderedLessons(in: context).last?.id, custom)
        XCTAssertEqual(mine.nextLesson(in: context)?.name, "Morning")
        XCTAssertEqual(MyCourse().lessonGroups(in: context), [])
    }

    /// The learner's own lessons first, then the converted ones, course by course.
    func testOwnLessonsAreFollowedByConvertedOnesPerCourse() {
        var mine = MyCourse.starting(course: course(1, [morning, shopping]))
        _ = mine.addLesson(named: "Mine")
        mine.addCourse(course(1, [evening], id: "d8k2mq"), in: ctx([]))
        // An evening lesson of the first course, stored after the other course's.
        mine.addCourse(course(2, [morning, shopping, evening]), in: ctx([]))
        let gone = ctx([], withdrawn: [id, "d8k2mq"])
        mine.reconcile(in: gone)
        let groups = mine.lessonGroups(in: gone)
        XCTAssertEqual(groups.map(\.kind), [.own])
        XCTAssertEqual(groups[0].lessons.map(\.name), ["Mine", "Morning", "Shopping", "Evening", "Evening"])
        XCTAssertEqual(groups[0].lessons.map(\.origin?.course), [nil, id, id, id, "d8k2mq"])
        XCTAssertEqual(mine.orderedLessons(in: gone), groups[0].lessons)
    }
}
