import Foundation

/// What an update did to one lesson of a course.
public struct LessonChange: Equatable, Sendable {
    public var lessonID: String
    /// The lesson's title now.
    public var title: String
    public var added: [ItemRef]
    public var removed: [ItemRef]
    public var renamed: Bool

    public init(lessonID: String, title: String, added: [ItemRef], removed: [ItemRef], renamed: Bool) {
        self.lessonID = lessonID
        self.title = title
        self.added = added
        self.removed = removed
        self.renamed = renamed
    }
}

/// What changed between two revisions of a course. A goal, note or order change alone is not a change.
public struct CourseChanges: Equatable, Sendable {
    public var newLessons: [CatalogueLesson]
    public var changed: [LessonChange]
    public var removedLessons: [CatalogueLesson]

    public init(newLessons: [CatalogueLesson], changed: [LessonChange], removedLessons: [CatalogueLesson]) {
        self.newLessons = newLessons
        self.changed = changed
        self.removedLessons = removedLessons
    }

    public var isEmpty: Bool { newLessons.isEmpty && changed.isEmpty && removedLessons.isEmpty }

    /// New and changed lessons in the current order, removed ones in the seen order. Lessons are matched by id.
    public static func between(seen: CatalogueCourse, current: CatalogueCourse) -> CourseChanges {
        var changes = CourseChanges(newLessons: [], changed: [], removedLessons: [])
        for lesson in current.lessons {
            guard let old = seen.lessons.first(where: { $0.id == lesson.id }) else {
                changes.newLessons.append(lesson)
                continue
            }
            let change = LessonChange(
                lessonID: lesson.id, title: lesson.title,
                added: lesson.items.filter { !old.items.contains($0) },
                removed: old.items.filter { !lesson.items.contains($0) },
                renamed: old.title != lesson.title
            )
            if change.renamed || !change.added.isEmpty || !change.removed.isEmpty { changes.changed.append(change) }
        }
        changes.removedLessons = seen.lessons.filter { old in !current.lessons.contains { $0.id == old.id } }
        return changes
    }
}

/// How a lesson of My course is marked while an update of its course has not been acknowledged.
public enum LessonMarker: Equatable, Sendable {
    case new
    /// - addedSinceDone: `addedCount` when the lesson is marked done, else 0.
    /// - addedCount: items the author added that are in the lesson and that the learner had not added
    ///   themselves. 0 for a lesson finished on the updated revision: they were there.
    /// - learnerKeptRemoved: items the author took out that stay because the learner had added them.
    ///
    /// All three can be 0: the lesson was renamed, or items only went away.
    case updated(addedSinceDone: Int, addedCount: Int, learnerKeptRemoved: Int)
}

/// The course a lesson of the learner's own came from, kept when the course was withdrawn or its author
/// removed the lesson.
public struct CourseOrigin: Codable, Hashable, Sendable {
    public var course: String
    public var title: String
    public var author: CourseCredit

    public init(course: String, title: String, author: CourseCredit) {
        self.course = course
        self.title = title
        self.author = author
    }
}

/// A withdrawn course whose lessons became the learner's own; kept until the learner dismisses it.
public struct WithdrawnCourseNotice: Codable, Hashable, Sendable, Identifiable {
    public var courseID: String
    public var title: String
    /// How many lessons became the learner's own.
    public var lessonCount: Int

    public var id: String { courseID }

    public init(courseID: String, title: String, lessonCount: Int) {
        self.courseID = courseID
        self.title = title
        self.lessonCount = lessonCount
    }
}

// MARK: - Updates

public extension MyCourse {
    /// The started courses with a newer revision than the learner last acknowledged, and what changed
    /// for them: only items in the data, and no lesson the learner deleted.
    func pendingUpdates(in context: CourseContext) -> [(course: CatalogueCourse, changes: CourseChanges)] {
        let deleted = Set(removedSources)
        return courseIDs.compactMap { id in
            guard let current = applicable(id, in: context), let seen = seen[id], current.revision > seen.revision
            else { return nil }
            let isDeleted = { (lesson: String) in
                deleted.contains(.course(CourseLessonKey(course: id, lesson: lesson)))
            }
            var changes = CourseChanges.between(seen: seen, current: current)
            changes.newLessons.removeAll { isDeleted($0.id) }
            changes.removedLessons.removeAll { isDeleted($0.id) }
            changes.changed = changes.changed.compactMap { change in
                var change = change
                change.added = change.added.filter(context.known.contains)
                change.removed = change.removed.filter(context.known.contains)
                let isChange = change.renamed || !change.added.isEmpty || !change.removed.isEmpty
                return isChange && !isDeleted(change.lessonID) ? change : nil
            }
            return changes.isEmpty ? nil : (current, changes)
        }
    }

    /// The marker of a resolved lesson, until its course's update is acknowledged.
    func marker(for lesson: CourseLesson, in context: CourseContext) -> LessonMarker? {
        marker(for: lesson, updates: pendingUpdates(in: context))
    }

    /// The same from `updates` (`pendingUpdates(in:)`), so a list of lessons works them out once.
    func marker(
        for lesson: CourseLesson, updates: [(course: CatalogueCourse, changes: CourseChanges)]
    ) -> LessonMarker? {
        guard case let .course(key) = lesson.source,
              let update = updates.first(where: { $0.course.id == key.course })
        else { return nil }
        let changes = update.changes
        if changes.newLessons.contains(where: { $0.id == key.lesson }) { return .new }
        guard let change = changes.changed.first(where: { $0.lessonID == key.lesson }) else { return nil }
        let kept = keptItems(of: change, in: key.course).count
        if lesson.isDone, let finished = doneRevision[.source(.course(key))], finished >= update.course.revision {
            // Additions alone are nothing to point at.
            guard change.renamed || !change.removed.isEmpty else { return nil }
            return .updated(addedSinceDone: 0, addedCount: 0, learnerKeptRemoved: kept)
        }
        let own = lessons.first { $0.id == lesson.id }?.added ?? []
        let added = change.added.filter { !own.contains($0) && lesson.items.contains($0) }.count
        return .updated(addedSinceDone: lesson.isDone ? added : 0, addedCount: added, learnerKeptRemoved: kept)
    }

    /// The items the author took out of a lesson that stay, because the learner had added them.
    func keptItems(of change: LessonChange, in courseID: String) -> [ItemRef] {
        let source = LessonSource.course(CourseLessonKey(course: courseID, lesson: change.lessonID))
        let own = lessons.first { $0.source == source }?.added ?? []
        return change.removed.filter(own.contains)
    }

    /// The learner has seen the course's update: the current copy becomes the one later updates are
    /// compared with. Lessons its author removed are converted or dropped first.
    mutating func acknowledge(_ courseID: String, in context: CourseContext) {
        guard courseIDs.contains(courseID), let current = applicable(courseID, in: context) else { return }
        convertRemovedLessons(of: current, in: context)
        seen[courseID] = current
        latest[courseID] = current
    }

    /// Brings My course in line with the catalogue: withdrawn courses and lessons their author removed
    /// become the learner's own, and the newest copy of each started course is kept. Acknowledges
    /// nothing. A course that is neither offered nor withdrawn (not loaded yet) is left alone.
    mutating func reconcile(in context: CourseContext) {
        _ = convertWithdrawn(in: context)
        convertRemovedLessons(in: context)
        for id in courseIDs {
            if let current = applicable(id, in: context) { latest[id] = current }
        }
    }

    /// The offered copy, unless it is older than one this device has applied (the bundled file, after
    /// the saved one was lost): that one must not remove lessons or bring an update back.
    private func applicable(_ courseID: String, in context: CourseContext) -> CatalogueCourse? {
        guard let current = offered(courseID, in: context) else { return nil }
        let newest = max(latest[courseID]?.revision ?? .min, seen[courseID]?.revision ?? .min)
        return current.revision >= newest ? current : nil
    }
}

// MARK: - Lessons that become the learner's own

public extension MyCourse {
    /// Started courses that are withdrawn and still followed.
    func withdrawnToConvert(in context: CourseContext) -> [String] {
        courseIDs.filter(context.withdrawn.contains)
    }

    /// Turns every lesson of a withdrawn course into the learner's own, stops following the course and
    /// leaves a notice. Returns the titles of the courses that got one: a course with no lessons left
    /// in My course gets none.
    mutating func convertWithdrawn(in context: CourseContext) -> [String] {
        var titles: [String] = []
        for id in withdrawnToConvert(in: context) {
            if let last = pendingLessons(in: context).last(where: { $0.isLesson(of: id) }) {
                _ = materialise(last.id, in: context)
            }
            let indices = lessons.indices.filter { lessons[$0].isLesson(of: id) }
            let title = courseCopy(id, in: context)?.title ?? id
            for i in indices { convertToOwn(at: i, in: context) }
            courseIDs.removeAll { $0 == id }
            seen[id] = nil
            latest[id] = nil
            startedOn[id] = nil
            if indices.isEmpty { continue }
            withdrawnNotices.removeAll { $0.courseID == id }
            withdrawnNotices.append(WithdrawnCourseNotice(courseID: id, title: title, lessonCount: indices.count))
            titles.append(title)
        }
        return titles
    }

    /// Lessons their author removed from an offered course: the learner's own when they edited the
    /// lesson, added an item to it or marked it done, otherwise gone.
    mutating func convertRemovedLessons(in context: CourseContext) {
        for id in courseIDs {
            if let current = applicable(id, in: context) { convertRemovedLessons(of: current, in: context) }
        }
    }

    mutating func dismissWithdrawnNotice(_ courseID: String) {
        withdrawnNotices.removeAll { $0.courseID == courseID }
    }

    /// The title of a course the learner started, from the newest copy kept; after a withdrawal from its
    /// notice, or from a lesson that came from it. Nil when My course has nothing of it.
    func knownTitle(ofCourse courseID: String) -> String? {
        (latest[courseID] ?? seen[courseID])?.title
            ?? withdrawnNotices.first { $0.courseID == courseID }?.title
            ?? lessons.first { $0.origin?.course == courseID }?.origin?.title
    }

    /// Whether My course shows that a course it held was withdrawn: its notice, or a lesson that came from it,
    /// and no copy any more. A course that is still followed keeps one, so it is only missing for now.
    func wasWithdrawn(_ courseID: String) -> Bool {
        guard latest[courseID] == nil, seen[courseID] == nil else { return false }
        return withdrawnNotices.contains { $0.courseID == courseID } || lessons.contains { $0.origin?.course == courseID }
    }

    /// Whether a lesson the author removed is still in My course as one of the learner's own. Ask only
    /// right after `reconcile` or `acknowledge`: before them it isn't converted yet, and later the
    /// learner may have deleted it.
    func keepsRemovedLesson(_ lessonID: String, of courseID: String) -> Bool {
        let id = Self.lessonID(for: .course(CourseLessonKey(course: courseID, lesson: lessonID)))
        return lessons.contains { $0.id == id && $0.source == nil && $0.origin?.course == courseID }
    }
}

extension MyCourse {
    mutating func convertRemovedLessons(of current: CatalogueCourse, in context: CourseContext) {
        let offered = Set(current.lessons.map(\.id))
        func isGone(_ edit: CourseLessonEdit) -> Bool {
            if case let .course(key) = edit.source { key.course == current.id && !offered.contains(key.lesson) } else { false }
        }
        // Done, but never stored.
        if let last = pendingLessons(in: context).last(where: isGone) { _ = materialise(last.id, in: context) }
        for i in lessons.indices.reversed() where isGone(lessons[i]) {
            // An added item is the learner's even when the author has it too by now.
            if done.contains(lessons[i].doneKey) || !lessons[i].added.isEmpty || differsFromCopy(lessons[i], in: context) {
                convertToOwn(at: i, in: context)
            } else {
                lessons.remove(at: i)
            }
        }
    }

    /// Another name or other items than the source's, whether or not the data has them.
    private func differsFromCopy(_ edit: CourseLessonEdit, in context: CourseContext) -> Bool {
        guard let source = edit.source else { return false }
        let base = sourceItems(for: source, in: context)
        return (edit.name ?? base.title) != base.title || arrangedItems(of: edit, over: base.items) != base.items
    }

    /// Makes a course lesson the learner's own, with the same id, name, items and done mark.
    private mutating func convertToOwn(at index: Int, in context: CourseContext) {
        let edit = lessons[index]
        guard case let .course(key)? = edit.source else { return }
        let base = sourceItems(for: .course(key), in: context)
        lessons[index] = CourseLessonEdit(
            id: edit.id,
            // The id only when no copy was kept: a lesson of the learner's own always has a name.
            name: edit.name ?? (base.title.isEmpty ? key.lesson : base.title),
            added: arrangedItems(of: edit, over: base.items),
            origin: courseCopy(key.course, in: context).map {
                CourseOrigin(course: key.course, title: $0.title, author: $0.author)
            }
        )
        if clearDone(edit.doneKey) { done.insert(.own(edit.id)) }
    }
}

private extension CourseLessonEdit {
    func isLesson(of courseID: String) -> Bool {
        if case let .course(key) = source { key.course == courseID } else { false }
    }
}
