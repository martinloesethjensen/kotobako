import CryptoKit
import Foundation

/// A textbook lesson, such as Genki I lesson 12.
public struct LessonKey: Codable, Hashable, Sendable {
    public var book: String
    public var lesson: Int

    public init(book: String, lesson: Int) {
        self.book = book
        self.lesson = lesson
    }
}

/// A lesson of a course written by a reviewer (`courses.json`).
public struct CourseLessonKey: Codable, Hashable, Sendable {
    public var course: String
    public var lesson: String

    public init(course: String, lesson: String) {
        self.course = course
        self.lesson = lesson
    }
}

/// What a lesson of My course follows: a textbook lesson or a course lesson. Encoded as
/// `{"textbook": {...}}` or `{"course": {...}}`.
public enum LessonSource: Codable, Hashable, Sendable {
    case textbook(LessonKey)
    case course(CourseLessonKey)

    private enum CodingKeys: String, CodingKey { case textbook, course }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let key = try c.decodeIfPresent(LessonKey.self, forKey: .textbook) {
            self = .textbook(key)
        } else {
            self = .course(try c.decode(CourseLessonKey.self, forKey: .course))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .textbook(key): try c.encode(key, forKey: .textbook)
        case let .course(key): try c.encode(key, forKey: .course)
        }
    }
}

/// What a done mark is keyed by: the lesson's source (so it survives an update of that lesson), or
/// a custom lesson's own id.
public enum DoneKey: Codable, Hashable, Sendable {
    case source(LessonSource)
    case own(UUID)

    private enum CodingKeys: String, CodingKey { case source, own }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let source = try c.decodeIfPresent(LessonSource.self, forKey: .source) {
            self = .source(source)
        } else {
            self = .own(try c.decode(UUID.self, forKey: .own))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .source(source): try c.encode(source, forKey: .source)
        case let .own(id): try c.encode(id, forKey: .own)
        }
    }
}

/// One stored lesson of My course: a custom lesson (`source == nil`) or the learner's edits over a
/// textbook or course lesson. Linked lessons store only edits, so changes in the data still apply.
public struct CourseLessonEdit: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    /// The learner's name for the lesson; nil follows the source's title. Custom lessons always set it.
    public var name: String?
    public var source: LessonSource?
    /// Items added on top of the source lesson (or, for a custom lesson, all of its items).
    public var added: [ItemRef]
    /// Source items the learner took out.
    public var removed: [ItemRef]
    /// Items that come first, in this order; the rest keep their order.
    public var order: [ItemRef]
    /// The course a custom lesson was converted from, if any.
    public var origin: CourseOrigin?

    public init(id: UUID = UUID(), name: String? = nil, source: LessonSource? = nil,
                added: [ItemRef] = [], removed: [ItemRef] = [], order: [ItemRef] = [], origin: CourseOrigin? = nil) {
        self.id = id
        self.name = name
        self.source = source
        self.added = added
        self.removed = removed
        self.order = order
        self.origin = origin
    }

    /// The done-mark key for this lesson.
    var doneKey: DoneKey { source.map(DoneKey.source) ?? .own(id) }
}

/// A lesson of My course resolved against the current data.
public struct CourseLesson: Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var source: LessonSource?
    /// What the lesson holds, in order, present in the data.
    public var items: [ItemRef]
    /// True when any included grammar point is there because of an unreviewed textbook mapping.
    public var unreviewed: Bool
    /// The course author's goal and note (course lessons whose course is offered).
    public var goal: String?
    public var note: String?
    public var isDone: Bool
    /// True when the learner's edits make a linked lesson differ from its source: another name, or
    /// items added, taken out or moved. Never true for a custom lesson.
    public var isEdited: Bool
    /// The course a lesson of the learner's own was converted from, if any.
    public var origin: CourseOrigin?

    public init(id: UUID, name: String, source: LessonSource?, items: [ItemRef], unreviewed: Bool,
                goal: String? = nil, note: String? = nil, isDone: Bool = false, isEdited: Bool = false,
                origin: CourseOrigin? = nil) {
        self.id = id
        self.name = name
        self.source = source
        self.items = items
        self.unreviewed = unreviewed
        self.goal = goal
        self.note = note
        self.isDone = isDone
        self.isEdited = isEdited
        self.origin = origin
    }

    /// The lesson's grammar points, in order (what the Grammar tab's My course mode shows).
    public var grammarIDs: [String] { items.filter { $0.kind == .grammar }.map(\.id) }

    /// The textbook lesson this lesson follows, if any.
    public var textbookLesson: LessonKey? {
        if case let .textbook(key) = source { key } else { nil }
    }
}

/// The learner's on-device course: edits over the lessons of the chosen textbooks and started courses,
/// plus custom lessons. Source lessons with no edit (for example ones that arrived with a data update)
/// appear after the stored lessons, unless the learner deleted them.
///
/// Stored as JSON (`format` 2). A value without `format` is the first format (grammar ids as strings,
/// `base`, `removedBaseLessons`) and is read as-is; only format 2 is written.
public struct MyCourse: Codable, Equatable, Sendable {
    public static let currentFormat = 2

    public var format: Int
    public var baseBookIDs: [String]
    /// Started courses, in start order.
    public var courseIDs: [String]
    public var lessons: [CourseLessonEdit]
    public var removedSources: [LessonSource]
    public var done: Set<DoneKey>
    /// The course revision each done course lesson was finished on: what its author added up to then is
    /// not new since. Missing for a lesson marked done before this was stored.
    public var doneRevision: [DoneKey: Int]
    /// Each started course as the learner last acknowledged it: what an update is compared with.
    public var seen: [String: CatalogueCourse]
    /// The newest offered copy of each started course this device has applied, so a withdrawal or a
    /// removed lesson keeps what the learner had, acknowledged or not.
    public var latest: [String: CatalogueCourse]
    /// The day each course was started (`yyyy-MM-dd`).
    public var startedOn: [String: String]
    /// Withdrawn courses the learner hasn't dismissed the notice of.
    public var withdrawnNotices: [WithdrawnCourseNotice]

    public init(baseBookIDs: [String] = [], courseIDs: [String] = [], lessons: [CourseLessonEdit] = [],
                removedSources: [LessonSource] = [], done: Set<DoneKey> = [], doneRevision: [DoneKey: Int] = [:],
                seen: [String: CatalogueCourse] = [:], latest: [String: CatalogueCourse] = [:],
                startedOn: [String: String] = [:],
                withdrawnNotices: [WithdrawnCourseNotice] = []) {
        self.format = Self.currentFormat
        self.baseBookIDs = baseBookIDs
        self.courseIDs = courseIDs
        self.lessons = lessons
        self.removedSources = removedSources
        self.done = done
        self.doneRevision = doneRevision
        self.seen = seen
        self.latest = latest
        self.startedOn = startedOn
        self.withdrawnNotices = withdrawnNotices
    }

    /// One edit per mapped lesson of `bookIDs`, by book then lesson number. Empty `bookIDs` gives an empty course.
    public static func starting(from bookIDs: [String], in context: CourseContext) -> MyCourse {
        var course = MyCourse(baseBookIDs: bookIDs)
        course.lessons = course.pendingLessons(in: context)
        return course
    }

    /// One edit per lesson of `course`, following it.
    public static func starting(course: CatalogueCourse, on date: Date = .now) -> MyCourse {
        var mine = MyCourse()
        mine.appendCourse(course, on: date)
        return mine
    }

    public func resolved(in context: CourseContext) -> [CourseLesson] {
        (lessons + pendingLessons(in: context)).map { resolve($0, in: context) }
    }

    /// The first resolved lesson containing `grammarID`.
    public func lessonTag(for grammarID: String, in context: CourseContext) -> CourseLesson? {
        resolved(in: context).first { $0.grammarIDs.contains(grammarID) }
    }

    // MARK: - Adding sources

    /// "Add after your lessons": the course's lessons come after every current lesson. Adding it again
    /// is an explicit ask, so lessons the learner deleted from it come back. An older revision than the
    /// newest one applied here (the bundled file, after the saved one was lost) gives way to that one.
    public mutating func addCourse(_ course: CatalogueCourse, in context: CourseContext, on date: Date = .now) {
        let course = latest[course.id].flatMap { $0.revision > course.revision ? $0 : nil } ?? course
        lessons.append(contentsOf: pendingLessons(in: context))
        // The copies are replaced below, and with them what such a lesson resolves from.
        convertRemovedLessons(of: course, in: context)
        removedSources.removeAll {
            if case let .course(key) = $0 { key.course == course.id } else { false }
        }
        appendCourse(course, on: date)
    }

    /// A textbook's mapped lessons come after every current lesson; adding it again restores deleted ones.
    public mutating func addBook(_ id: String, in context: CourseContext) {
        lessons.append(contentsOf: pendingLessons(in: context))
        removedSources.removeAll {
            if case let .textbook(key) = $0 { key.book == id } else { false }
        }
        if !baseBookIDs.contains(id) { baseBookIDs.append(id) }
        // Stored now, so a lesson the learner adds later goes below them.
        lessons.append(contentsOf: pendingLessons(in: context))
    }

    private mutating func appendCourse(_ course: CatalogueCourse, on date: Date) {
        if !courseIDs.contains(course.id) { courseIDs.append(course.id) }
        seen[course.id] = course
        latest[course.id] = course
        startedOn[course.id] = WordBankDates.day(date)
        let existing = Set(lessons.compactMap(\.source))
        for lesson in course.lessons {
            let source = LessonSource.course(CourseLessonKey(course: course.id, lesson: lesson.id))
            if existing.contains(source) { continue }
            lessons.append(CourseLessonEdit(id: unusedLessonID(for: source), source: source))
        }
    }

    // MARK: - Done marks and progress

    public mutating func setDone(_ isDone: Bool, lesson id: UUID, in context: CourseContext) {
        guard let edit = (lessons + pendingLessons(in: context)).first(where: { $0.id == id }) else { return }
        guard isDone else {
            clearDone(edit.doneKey)
            return
        }
        done.insert(edit.doneKey)
        if case let .course(key) = edit.source { doneRevision[edit.doneKey] = latest[key.course]?.revision }
    }

    /// Takes a done mark away, with the revision it was made on. False when there was none.
    @discardableResult
    mutating func clearDone(_ key: DoneKey) -> Bool {
        doneRevision[key] = nil
        return done.remove(key) != nil
    }

    /// Done and total lessons among those `matching`.
    public func progress(in context: CourseContext, matching include: (CourseLesson) -> Bool = { _ in true })
        -> (done: Int, total: Int) {
        let shown = orderedLessons(in: context).filter(include)
        return (shown.filter(\.isDone).count, shown.count)
    }

    /// The first lesson not marked done, in the order My course shows them.
    public func nextLesson(in context: CourseContext) -> CourseLesson? {
        orderedLessons(in: context).first { !$0.isDone }
    }

    // MARK: - Editing

    public mutating func addLesson(named name: String) -> UUID {
        let edit = CourseLessonEdit(name: name)
        lessons.append(edit)
        return edit.id
    }

    public mutating func rename(_ id: UUID, to name: String?, in context: CourseContext) {
        guard let i = materialise(id, in: context) else { return }
        // A custom lesson always has a name.
        if name == nil && lessons[i].source == nil { return }
        lessons[i].name = name
    }

    /// Stores a course lesson that is only following its course so far, when the learner opens it: they can
    /// still mark it done or edit it if its author removes it meanwhile. Any other lesson is left as it is.
    public mutating func keepLesson(_ id: UUID, in context: CourseContext) {
        guard case .course = pendingLessons(in: context).first(where: { $0.id == id })?.source else { return }
        _ = materialise(id, in: context)
    }

    /// Deleting a linked lesson records its source so it does not come back. A source lesson that has
    /// no edit yet only has its source recorded.
    public mutating func deleteLesson(_ id: UUID, in context: CourseContext) {
        if let i = lessons.firstIndex(where: { $0.id == id }) {
            let edit = lessons.remove(at: i)
            clearDone(edit.doneKey)
            if let source = edit.source { recordRemoved(source) }
        } else if let pending = pendingLessons(in: context).first(where: { $0.id == id }), let source = pending.source {
            clearDone(pending.doneKey)
            recordRemoved(source)
        }
    }

    /// Re-adding a removed source item restores it, in its place in the source; any other item is
    /// appended to `added`.
    public mutating func add(_ item: ItemRef, to lesson: UUID, in context: CourseContext) {
        guard let i = materialise(lesson, in: context) else { return }
        let base = lessons[i].source.map { sourceItems(for: $0, in: context).items } ?? []
        if base.contains(item) {
            if lessons[i].removed.contains(item) { restoreOrder(of: item, at: i, over: base) }
            lessons[i].removed.removeAll { $0 == item }
            return
        }
        lessons[i].removed.removeAll { $0 == item }
        if !lessons[i].added.contains(item) { lessons[i].added.append(item) }
    }

    /// Puts `item`, which the learner took out, back into the lesson's custom order: after the nearest
    /// source item before it that is still in the lesson, else before the nearest one after it. When
    /// that neighbour isn't in the order, the item follows the source already.
    private mutating func restoreOrder(of item: ItemRef, at index: Int, over base: [ItemRef]) {
        guard !lessons[index].order.contains(item), let place = base.firstIndex(of: item) else { return }
        let shown = Set(arrangedItems(of: lessons[index], over: base))
        if let before = base[..<place].last(where: shown.contains) {
            if let i = lessons[index].order.firstIndex(of: before) { lessons[index].order.insert(item, at: i + 1) }
        } else if let after = base[(place + 1)...].first(where: shown.contains),
                  let i = lessons[index].order.firstIndex(of: after) {
            lessons[index].order.insert(item, at: i)
        }
    }

    /// An added item is deleted from `added`; a source item is recorded in `removed`.
    public mutating func remove(_ item: ItemRef, from lesson: UUID, in context: CourseContext) {
        guard let i = materialise(lesson, in: context) else { return }
        lessons[i].added.removeAll { $0 == item }
        lessons[i].order.removeAll { $0 == item }
        if let source = lessons[i].source, sourceItems(for: source, in: context).items.contains(item),
           !lessons[i].removed.contains(item) {
            lessons[i].removed.append(item)
        }
    }

    public mutating func setOrder(_ items: [ItemRef], in lesson: UUID, in context: CourseContext) {
        guard let i = materialise(lesson, in: context) else { return }
        lessons[i].order = items
    }

    /// The source items the learner took out of the lesson, in source order: what `add` can put back.
    /// Empty for a custom lesson. One the source or the data no longer has is left out.
    public func removedItems(from lesson: UUID, in context: CourseContext) -> [ItemRef] {
        guard let edit = lessons.first(where: { $0.id == lesson }), let source = edit.source else { return [] }
        let removed = Set(edit.removed)
        return sourceItems(for: source, in: context).items
            .filter { removed.contains($0) && context.known.contains($0) }
    }

    // MARK: - Resolution

    /// Source lessons with no edit and not deleted: textbook lessons of `baseBookIDs` with mapped points
    /// (by book in textbook order, then lesson number), then lessons of the started courses (in start
    /// order, then course order), each with an id derived from its source. A lesson its author removed
    /// counts while it is marked done, until `convertRemovedLessons` makes it the learner's own.
    func pendingLessons(in context: CourseContext) -> [CourseLessonEdit] {
        let edited = Set(lessons.compactMap(\.source))
        let deleted = Set(removedSources)
        let books = Set(baseBookIDs)
        var keys: Set<LessonKey> = []
        for point in context.points {
            for ref in point.taughtIn where books.contains(ref.book) {
                keys.insert(LessonKey(book: ref.book, lesson: ref.lesson))
            }
        }
        let bookRank = { (book: String) -> Int in
            if let i = context.textbooks.firstIndex(where: { $0.id == book }) { return i }
            return context.textbooks.count + (baseBookIDs.firstIndex(of: book) ?? 0)
        }
        let textbook = keys
            .sorted { (bookRank($0.book), $0.lesson) < (bookRank($1.book), $1.lesson) }
            .map(LessonSource.textbook)
        let course = courseIDs.flatMap { id in
            let current = (courseCopy(id, in: context)?.lessons ?? []).map(\.id)
            let earlier = [latest[id], seen[id]].compactMap(\.self).flatMap(\.lessons).map(\.id)
            let gone = earlier.reduce(into: [String]()) { gone, lesson in
                let source = LessonSource.course(CourseLessonKey(course: id, lesson: lesson))
                if !current.contains(lesson), !gone.contains(lesson), done.contains(.source(source)) { gone.append(lesson) }
            }
            return (current + gone).map { LessonSource.course(CourseLessonKey(course: id, lesson: $0)) }
        }
        return (textbook + course)
            .filter { !edited.contains($0) && !deleted.contains($0) }
            .map { CourseLessonEdit(id: unusedLessonID(for: $0), source: $0) }
    }

    func offered(_ courseID: String, in context: CourseContext) -> CatalogueCourse? {
        context.catalogue.first { $0.id == courseID }
    }

    /// The course as offered, else the newest copy kept on this device.
    public func courseCopy(_ courseID: String, in context: CourseContext) -> CatalogueCourse? {
        offered(courseID, in: context) ?? latest[courseID] ?? seen[courseID]
    }

    /// The source lesson's items (grammar ids marked unreviewed where a textbook mapping is), its title,
    /// and the author's goal and note when the course offers it. A course lesson that isn't offered (its
    /// course is withdrawn or not loaded, or its author removed it) comes from the copies kept here.
    func sourceItems(for source: LessonSource, in context: CourseContext)
        -> (items: [ItemRef], unreviewed: Set<String>, title: String, goal: String?, note: String?) {
        switch source {
        case let .textbook(key):
            var items: [ItemRef] = []
            var unreviewed: Set<String> = []
            for point in context.points {
                let refs = point.taughtIn.filter { $0.book == key.book && $0.lesson == key.lesson }
                guard !refs.isEmpty else { continue }
                items.append(.grammar(point.id))
                if refs.contains(where: { !$0.reviewed }) { unreviewed.insert(point.id) }
            }
            let book = context.textbooks.first { $0.id == key.book }?.title ?? key.book
            return (items, unreviewed, "\(book) · Lesson \(key.lesson)", nil, nil)
        case let .course(key):
            let find = { (course: CatalogueCourse?) in course?.lessons.first { $0.id == key.lesson } }
            let live = find(offered(key.course, in: context))
            let lesson = live ?? find(latest[key.course]) ?? find(seen[key.course])
            return (lesson?.items ?? [], [], lesson?.title ?? "", live?.goal, live?.note)
        }
    }

    /// The lesson's items over its source's: without the removed ones, with the added ones, in the
    /// learner's order. Items missing from the data are kept.
    func arrangedItems(of edit: CourseLessonEdit, over base: [ItemRef]) -> [ItemRef] {
        let removed = Set(edit.removed)
        var items = base.filter { !removed.contains($0) }
        for item in edit.added where !items.contains(item) { items.append(item) }
        let ordered = edit.order.filter(items.contains).reduce(into: [ItemRef]()) { if !$0.contains($1) { $0.append($1) } }
        return ordered + items.filter { !ordered.contains($0) }
    }

    private func resolve(_ edit: CourseLessonEdit, in context: CourseContext) -> CourseLesson {
        var sourceItems: [ItemRef] = []
        var unreviewed: Set<String> = []
        var title = ""
        var goal: String?
        var note: String?
        if let source = edit.source {
            let base = self.sourceItems(for: source, in: context)
            sourceItems = base.items
            unreviewed = base.unreviewed
            title = base.title
            goal = base.goal
            note = base.note
        }
        let items = arrangedItems(of: edit, over: sourceItems).filter(context.known.contains)
        // Compared with the source rather than read from the edit, so an undone change, a first-format
        // lesson's stored title and an item missing from the data don't count.
        let isEdited = edit.source != nil
            && ((edit.name ?? title) != title || items != sourceItems.filter(context.known.contains))

        return CourseLesson(
            id: edit.id, name: edit.name ?? title, source: edit.source, items: items,
            unreviewed: items.contains { $0.kind == .grammar && unreviewed.contains($0.id) },
            goal: goal, note: note, isDone: done.contains(edit.doneKey), isEdited: isEdited,
            origin: edit.origin
        )
    }

    /// The index of the edit for `id`. A source lesson with no edit yet is materialised in place: it,
    /// and any pending lessons resolved ahead of it, are appended to `lessons` so the order holds.
    mutating func materialise(_ id: UUID, in context: CourseContext) -> Int? {
        if let i = lessons.firstIndex(where: { $0.id == id }) { return i }
        let pending = pendingLessons(in: context)
        guard let p = pending.firstIndex(where: { $0.id == id }) else { return nil }
        lessons.append(contentsOf: pending[...p])
        return lessons.count - 1
    }

    private mutating func recordRemoved(_ source: LessonSource) {
        if !removedSources.contains(source) { removedSources.append(source) }
    }

    /// A stable id for a source lesson: the first 16 bytes of SHA-256 of "book:lesson" (textbook, as in
    /// the first format) or "course:<course>:<lesson>", marked as a v5-style UUID.
    static func lessonID(for source: LessonSource) -> UUID {
        switch source {
        case let .textbook(key): return lessonID(seed: "\(key.book):\(key.lesson)")
        case let .course(key): return lessonID(seed: "course:\(key.course):\(key.lesson)")
        }
    }

    /// The source's id, or another stable one when a stored lesson has it: a lesson converted to the
    /// learner's own keeps its id, and its course may offer it again.
    private func unusedLessonID(for source: LessonSource) -> UUID {
        let taken = Set(lessons.map(\.id))
        var id = Self.lessonID(for: source)
        while taken.contains(id) { id = Self.lessonID(seed: id.uuidString) }
        return id
    }

    private static func lessonID(seed: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data(seed.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    // MARK: - Coding

    private enum CodingKeys: String, CodingKey {
        case format, baseBookIDs, courseIDs, lessons, removedSources, done, doneRevision, seen, latest, startedOn
        case withdrawnNotices, removedBaseLessons
    }

    /// `doneRevision` as stored: a list, since its keys aren't strings.
    private struct DoneRevision: Codable {
        var lesson: DoneKey
        var revision: Int
    }

    /// The first format's lesson: grammar ids as strings and a textbook `base`.
    private struct V1Lesson: Decodable {
        var id: UUID
        var name: String
        var base: LessonKey?
        var added: [String]
        var removed: [String]
        var order: [String]
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = Self.currentFormat
        baseBookIDs = try c.decode([String].self, forKey: .baseBookIDs)
        if try c.decodeIfPresent(Int.self, forKey: .format) == nil {
            courseIDs = []
            lessons = try c.decode([V1Lesson].self, forKey: .lessons).map { v1 in
                CourseLessonEdit(
                    id: v1.id, name: v1.name, source: v1.base.map(LessonSource.textbook),
                    added: v1.added.map(ItemRef.grammar), removed: v1.removed.map(ItemRef.grammar),
                    order: v1.order.map(ItemRef.grammar)
                )
            }
            removedSources = (try c.decodeIfPresent([LessonKey].self, forKey: .removedBaseLessons) ?? [])
                .map(LessonSource.textbook)
            done = []
            doneRevision = [:]
            seen = [:]
            latest = [:]
            startedOn = [:]
            withdrawnNotices = []
        } else {
            courseIDs = try c.decodeIfPresent([String].self, forKey: .courseIDs) ?? []
            lessons = try c.decode([CourseLessonEdit].self, forKey: .lessons)
            removedSources = try c.decodeIfPresent([LessonSource].self, forKey: .removedSources) ?? []
            done = try c.decodeIfPresent(Set<DoneKey>.self, forKey: .done) ?? []
            doneRevision = Dictionary(
                (try c.decodeIfPresent([DoneRevision].self, forKey: .doneRevision) ?? []).map { ($0.lesson, $0.revision) },
                uniquingKeysWith: max)
            seen = try c.decodeIfPresent([String: CatalogueCourse].self, forKey: .seen) ?? [:]
            latest = try c.decodeIfPresent([String: CatalogueCourse].self, forKey: .latest) ?? [:]
            startedOn = try c.decodeIfPresent([String: String].self, forKey: .startedOn) ?? [:]
            withdrawnNotices = try c.decodeIfPresent([WithdrawnCourseNotice].self, forKey: .withdrawnNotices) ?? []
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.currentFormat, forKey: .format)
        try c.encode(baseBookIDs, forKey: .baseBookIDs)
        try c.encode(courseIDs, forKey: .courseIDs)
        try c.encode(lessons, forKey: .lessons)
        try c.encode(removedSources, forKey: .removedSources)
        try c.encode(done.sorted { "\($0)" < "\($1)" }, forKey: .done)
        try c.encode(doneRevision.map { DoneRevision(lesson: $0.key, revision: $0.value) }
            .sorted { "\($0.lesson)" < "\($1.lesson)" }, forKey: .doneRevision)
        try c.encode(seen, forKey: .seen)
        try c.encode(latest, forKey: .latest)
        try c.encode(startedOn, forKey: .startedOn)
        try c.encode(withdrawnNotices, forKey: .withdrawnNotices)
    }
}
