/// The lessons of My course from one source, as its screens group them.
public struct LessonGroup: Equatable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable {
        case textbook(String)
        case course(String)
        /// The learner's own lessons, then the converted ones, course by course.
        case own
    }

    public var kind: Kind
    public var lessons: [CourseLesson]

    public var id: Kind { kind }

    public init(kind: Kind, lessons: [CourseLesson]) {
        self.kind = kind
        self.lessons = lessons
    }
}

public extension MyCourse {
    /// The resolved lessons by source: textbooks and courses in the order they first appear, the
    /// learner's own last. No group is empty.
    func lessonGroups(in context: CourseContext) -> [LessonGroup] {
        var groups: [LessonGroup] = []
        var own = LessonGroup(kind: .own, lessons: [])
        for lesson in resolved(in: context) {
            let kind: LessonGroup.Kind
            switch lesson.source {
            case let .textbook(key): kind = .textbook(key.book)
            case let .course(key): kind = .course(key.course)
            case nil:
                own.lessons.append(lesson)
                continue
            }
            if let i = groups.firstIndex(where: { $0.kind == kind }) {
                groups[i].lessons.append(lesson)
            } else {
                groups.append(LessonGroup(kind: kind, lessons: [lesson]))
            }
        }
        guard !own.lessons.isEmpty else { return groups }
        var origins: [String?] = [nil]
        for lesson in own.lessons where !origins.contains(lesson.origin?.course) { origins.append(lesson.origin?.course) }
        own.lessons = origins.flatMap { origin in own.lessons.filter { $0.origin?.course == origin } }
        return groups + [own]
    }

    /// The lessons in the order My course shows them: its groups, one after the other.
    func orderedLessons(in context: CourseContext) -> [CourseLesson] {
        lessonGroups(in: context).flatMap(\.lessons)
    }
}
