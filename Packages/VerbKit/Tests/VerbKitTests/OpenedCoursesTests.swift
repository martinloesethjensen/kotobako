import XCTest
@testable import VerbKit

final class OpenedCoursesTests: XCTestCase {
    private var suite = ""
    private var defaults: UserDefaults!

    override func setUp() {
        suite = "OpenedCoursesTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testNewUntilOpened() {
        var opened = OpenedCourses(defaults: defaults)
        XCTAssertTrue(opened.isNew("a"))
        opened.markOpened("a")
        opened.markOpened("a")
        XCTAssertFalse(opened.isNew("a"))
        XCTAssertTrue(opened.isNew("b"))
    }

    func testPersistsAcrossInstances() {
        var first = OpenedCourses(defaults: defaults)
        first.markOpened("a")
        var second = OpenedCourses(defaults: defaults)
        XCTAssertFalse(second.isNew("a"))
        second.markOpened("b")
        XCTAssertFalse(OpenedCourses(defaults: defaults).isNew("a"))
        XCTAssertFalse(OpenedCourses(defaults: defaults).isNew("b"))
    }
}
