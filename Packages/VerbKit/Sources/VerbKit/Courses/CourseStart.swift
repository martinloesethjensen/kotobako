/// Something My course can start from: a reviewer's course or a textbook (by id).
public enum CourseSource: Hashable, Sendable {
    case course(CatalogueCourse)
    case book(String)

    /// What "Start" means for this source against the learner's current My course.
    public enum StartStep: Equatable, Sendable {
        /// My course has a lesson from it: show My course, replace nothing.
        case open
        /// No My course yet: start it from this source.
        case start
        /// An empty My course: add the lessons without asking.
        case add
        /// My course has lessons: ask whether to add after them or start over.
        case ask(lessons: Int)
    }

    public func startStep(for mine: MyCourse?, in context: CourseContext) -> StartStep {
        guard let mine else { return .start }
        let lessons = mine.resolved(in: context)
        // By lessons, not by the stored id: one whose lessons were all deleted can be added again.
        let isIn = lessons.contains { lesson in
            switch (self, lesson.source) {
            case let (.course(course), .course(key)): key.course == course.id
            case let (.book(id), .textbook(key)): key.book == id
            default: false
            }
        }
        if isIn { return .open }
        return lessons.isEmpty ? .add : .ask(lessons: lessons.count)
    }

    /// How many lessons the source puts into My course.
    public func lessonCount(in context: CourseContext) -> Int {
        switch self {
        case let .course(course): course.lessons.count
        case let .book(id): MyCourse.starting(from: [id], in: context).resolved(in: context).count
        }
    }
}

public extension MyCourse {
    /// Where the current lessons come from: textbook titles, then course titles (in the order My
    /// course took them), and whether there are lessons of the learner's own.
    func sources(in context: CourseContext) -> (titles: [String], hasOwnLessons: Bool) {
        var books: Set<String> = []
        var courses: Set<String> = []
        var hasOwn = false
        for lesson in resolved(in: context) {
            switch lesson.source {
            case let .textbook(key): books.insert(key.book)
            case let .course(key): courses.insert(key.course)
            case nil: hasOwn = true
            }
        }
        let bookTitles = baseBookIDs.filter(books.contains).map { id in
            context.textbooks.first { $0.id == id }?.title ?? id
        }
        let courseTitles = courseIDs.filter(courses.contains).compactMap { id in
            context.catalogue.first { $0.id == id }?.title ?? seen[id]?.title
        }
        return (bookTitles + courseTitles, hasOwn)
    }
}

public extension CatalogueLesson {
    /// The items present in the loaded data: what My course shows of this lesson.
    func items(knownTo known: KnownItems) -> [ItemRef] {
        items.filter(known.contains)
    }
}

public extension CatalogueCourse {
    /// How many items of `kind` the lessons hold that are present in the loaded data.
    func count(of kind: ItemKind, knownTo known: KnownItems) -> Int {
        lessons.reduce(0) { $0 + $1.items(knownTo: known).filter { $0.kind == kind }.count }
    }
}
