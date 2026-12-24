import Foundation
import Observation

/// Holds My course and keeps it in `UserDefaults` as JSON. On-device only. A missing or unreadable
/// stored course loads as none. A course stored in the first format is re-saved in the current one
/// on load, so the conversion happens once.
@MainActor
@Observable
public final class CourseStore {
    public static let defaultsKey = "myCourse"

    public private(set) var course: MyCourse?

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        let data = defaults.data(forKey: Self.defaultsKey)
        self.course = data.flatMap { try? JSONDecoder().decode(MyCourse.self, from: $0) }
        if course != nil, let data, !Self.hasFormat(data) { save() }
    }

    private static func hasFormat(_ data: Data) -> Bool {
        ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["format"] != nil
    }

    public func start(from bookIDs: [String], in context: CourseContext) {
        course = .starting(from: bookIDs, in: context)
        save()
    }

    /// Starts My course from a course (the first course, or "Start over with this course").
    public func start(course catalogue: CatalogueCourse) {
        course = .starting(course: catalogue)
        save()
    }

    /// Replaces My course, its edits and done marks, with `catalogue`. Nothing else is touched.
    public func startOver(with catalogue: CatalogueCourse) {
        start(course: catalogue)
    }

    /// "Add after your lessons".
    public func add(course catalogue: CatalogueCourse, in context: CourseContext) {
        edit { $0.addCourse(catalogue, in: context) }
    }

    public func add(book id: String, in context: CourseContext) {
        edit { $0.addBook(id, in: context) }
    }

    public func setDone(_ isDone: Bool, lesson id: UUID, in context: CourseContext) {
        edit { $0.setDone(isDone, lesson: id, in: context) }
    }

    /// The learner opened the lesson (see `MyCourse.keepLesson`). Saves only a change.
    public func keepLesson(_ id: UUID, in context: CourseContext) {
        guard var updated = course else { return }
        updated.keepLesson(id, in: context)
        if updated != course { edit { $0 = updated } }
    }

    /// The learner has seen the course's update ("OK" or "See what changed").
    public func acknowledge(_ courseID: String, in context: CourseContext) {
        edit { $0.acknowledge(courseID, in: context) }
    }

    public func dismissWithdrawnNotice(_ courseID: String) {
        edit { $0.dismissWithdrawnNotice(courseID) }
    }

    /// Brings My course in line with the catalogue (see `MyCourse.reconcile`). Saves only a change.
    public func reconcile(in context: CourseContext) {
        guard var updated = course else { return }
        updated.reconcile(in: context)
        if updated != course { edit { $0 = updated } }
    }

    /// Applies `change` and saves. Does nothing when there is no course.
    public func edit(_ change: (inout MyCourse) -> Void) {
        guard var updated = course else { return }
        change(&updated)
        course = updated
        save()
    }

    public func clear() {
        course = nil
        defaults.removeObject(forKey: Self.defaultsKey)
    }

    private func save() {
        guard let course, let data = try? JSONEncoder().encode(course) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}
