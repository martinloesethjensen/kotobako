import XCTest
@testable import VerbKit

/// What the overview's button does, how big a source is, and what My course says it holds.
final class CourseStartTests: XCTestCase {
    private let textbooks = [Textbook(id: "genki-1", title: "Genki I", lessons: 12)]

    private func point(_ id: String, _ lessons: [Int] = []) -> GrammarPoint {
        GrammarPoint(id: id, title: id, summary: "", usages: [], attachment: [], conjugations: [], pitfalls: [], related: [],
                     taughtIn: lessons.map { LessonRef(book: "genki-1", lesson: $0, reviewed: true) })
    }

    private var points: [GrammarPoint] { [point("masu", [3]), point("teiru", [7]), point("node")] }

    private var course: CatalogueCourse {
        CatalogueCourse(
            id: "c7k2mq", revision: 1, since: "2026-11-10", title: "Everyday", summary: "S", levels: [.n5],
            author: CourseCredit(name: "Kenji", role: .teacher),
            lessons: [CatalogueLesson(id: "aaaaaa", title: "Morning", goal: "g",
                                      items: [.grammar("node"), .grammar("gone")])])
    }

    private func ctx(catalogue: [CatalogueCourse] = []) -> CourseContext {
        CourseContext(points: points, textbooks: textbooks, catalogue: catalogue, known: KnownItems(grammar: points))
    }

    func testWithoutMyCourseTheSourceStarts() {
        XCTAssertEqual(CourseSource.course(course).startStep(for: nil, in: ctx()), .start)
        XCTAssertEqual(CourseSource.book("genki-1").startStep(for: nil, in: ctx()), .start)
    }

    func testAnEmptyMyCourseGetsTheLessonsWithoutAsking() {
        XCTAssertEqual(CourseSource.course(course).startStep(for: MyCourse(), in: ctx()), .add)
    }

    func testMyCourseWithLessonsAsksAndCountsThem() {
        let mine = MyCourse.starting(from: ["genki-1"], in: ctx())
        XCTAssertEqual(CourseSource.course(course).startStep(for: mine, in: ctx()), .ask(lessons: 2))
    }

    func testASourceAlreadyInMyCourseOpensIt() {
        let fromCourse = MyCourse.starting(course: course)
        XCTAssertEqual(CourseSource.course(course).startStep(for: fromCourse, in: ctx()), .open)
        let fromBook = MyCourse.starting(from: ["genki-1"], in: ctx())
        XCTAssertEqual(CourseSource.book("genki-1").startStep(for: fromBook, in: ctx()), .open)
    }

    func testLessonCountOfASource() {
        XCTAssertEqual(CourseSource.course(course).lessonCount(in: ctx()), 1)
        XCTAssertEqual(CourseSource.book("genki-1").lessonCount(in: ctx()), 2)
    }

    func testSourceTitlesAreBooksThenCoursesAndOwnLessonsAreFlagged() {
        var mine = MyCourse.starting(course: course)
        mine.addBook("genki-1", in: ctx(catalogue: [course]))
        _ = mine.addLesson(named: "Mine")
        let sources = mine.sources(in: ctx(catalogue: [course]))
        XCTAssertEqual(sources.titles, ["Genki I", "Everyday"])
        XCTAssertTrue(sources.hasOwnLessons)
    }

    /// A course the data no longer offers is named from the copy last seen.
    func testSourceTitlesUseTheLastSeenCopy() {
        let sources = MyCourse.starting(course: course).sources(in: ctx())
        XCTAssertEqual(sources.titles, ["Everyday"])
        XCTAssertFalse(sources.hasOwnLessons)
    }

    func testCountsOnlyItemsPresentInTheData() {
        XCTAssertEqual(course.lessons[0].items(knownTo: ctx().known), [.grammar("node")])
        XCTAssertEqual(course.count(of: .grammar, knownTo: ctx().known), 1)
    }

    // MARK: Re-adding a source whose lessons were deleted

    private func deleteAll(_ mine: inout MyCourse, in context: CourseContext) {
        for lesson in mine.resolved(in: context) { mine.deleteLesson(lesson.id, in: context) }
    }

    func testABookWithAllLessonsDeletedCanBeAddedAgain() {
        let context = ctx()
        var mine = MyCourse.starting(from: ["genki-1"], in: context)
        deleteAll(&mine, in: context)
        let custom = mine.addLesson(named: "Mine")
        XCTAssertEqual(CourseSource.book("genki-1").startStep(for: mine, in: context), .ask(lessons: 1))
        mine.addBook("genki-1", in: context)
        XCTAssertEqual(mine.baseBookIDs, ["genki-1"])
        XCTAssertEqual(mine.removedSources, [])
        XCTAssertEqual(mine.resolved(in: context).map(\.name), ["Mine", "Genki I · Lesson 3", "Genki I · Lesson 7"])
        XCTAssertEqual(mine.resolved(in: context)[0].id, custom)
        XCTAssertEqual(CourseSource.book("genki-1").startStep(for: mine, in: context), .open)
    }

    func testACourseWithAllLessonsDeletedCanBeAddedAgain() {
        let context = ctx(catalogue: [course])
        var mine = MyCourse.starting(course: course)
        deleteAll(&mine, in: context)
        XCTAssertEqual(CourseSource.course(course).startStep(for: mine, in: context), .add)
        mine.addCourse(course, in: context)
        XCTAssertEqual(mine.courseIDs, ["c7k2mq"])
        XCTAssertEqual(mine.removedSources, [])
        XCTAssertEqual(mine.resolved(in: context).map(\.name), ["Morning"])
        XCTAssertEqual(CourseSource.course(course).startStep(for: mine, in: context), .open)
    }

    func testReAddingRestoresWithoutDuplicatingAndKeepsOtherSourcesDeleted() {
        let context = ctx(catalogue: [course])
        var mine = MyCourse.starting(course: course)
        mine.addBook("genki-1", in: context)
        let lessons = mine.resolved(in: context)
        mine.deleteLesson(lessons[0].id, in: context)
        mine.deleteLesson(lessons[1].id, in: context)
        mine.addBook("genki-1", in: context)
        XCTAssertEqual(mine.baseBookIDs, ["genki-1"])
        XCTAssertEqual(mine.resolved(in: context).map(\.name), ["Genki I · Lesson 7", "Genki I · Lesson 3"])
        XCTAssertEqual(mine.removedSources, [.course(CourseLessonKey(course: "c7k2mq", lesson: "aaaaaa"))])
    }

    /// A lesson that has no edit yet (it arrived with a data update) is still in My course.
    func testAPendingLessonCountsAsInMyCourse() {
        let mine = MyCourse(baseBookIDs: ["genki-1"])
        XCTAssertEqual(CourseSource.book("genki-1").startStep(for: mine, in: ctx()), .open)
    }

    func testAnAddedBooksLessonsStayAboveLaterOwnLessons() {
        let context = ctx()
        var mine = MyCourse()
        mine.addBook("genki-1", in: context)
        _ = mine.addLesson(named: "Mine")
        XCTAssertEqual(mine.resolved(in: context).map(\.name), ["Genki I · Lesson 3", "Genki I · Lesson 7", "Mine"])
    }
}
