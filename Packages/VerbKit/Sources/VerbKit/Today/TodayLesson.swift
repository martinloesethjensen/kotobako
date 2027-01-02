import Foundation

/// The "one new thing" on the Today card: the next lesson of My course, or a lesson at the learner's levels.
public enum TodayLesson: Equatable, Sendable {
    case course(CourseLesson)
    case grammar(GrammarPoint)

    public var id: String {
        switch self {
        case let .course(lesson): "course:\(lesson.id.uuidString)"
        case let .grammar(point): "grammar:\(point.id)"
        }
    }

    /// The lesson opened today stays for the rest of the day, even once it is marked done. Otherwise the
    /// next one of My course; without a course, or with all of it done, the first lesson not opened from
    /// Today before, easiest level first. Once all were opened, a different one each day.
    /// - Parameters:
    ///   - course: My course's lessons in order; empty without one.
    ///   - points: the lessons at the visible levels.
    public static func pick(
        course: [CourseLesson], points: [GrammarPoint], progress: TodayProgress, now: Date, calendar: Calendar = .current
    ) -> TodayLesson? {
        if let id = progress.openedID(on: now, calendar: calendar) {
            if let lesson = course.first(where: { TodayLesson.course($0).id == id }) { return .course(lesson) }
            if let point = points.first(where: { TodayLesson.grammar($0).id == id }) { return .grammar(point) }
        }
        if let next = course.first(where: { !$0.isDone }) { return .course(next) }
        let levels = Set(points.compactMap(\.jlpt)).sorted()
        let ordered = levels.flatMap { level in points.filter { $0.jlpt == level } } + points.filter { $0.jlpt == nil }
        let next = ordered.first { !progress.opened.contains(TodayLesson.grammar($0).id) }
            ?? DailyPick.element(of: ordered, on: now, calendar: calendar)
        return next.map(TodayLesson.grammar)
    }
}

/// Which lessons were opened from Today, and the one opened last. Stored as JSON under `defaultsKey`.
public struct TodayProgress: RawRepresentable, Equatable, Sendable {
    public static let defaultsKey = "today.progress"

    private struct Stored: Codable {
        var opened: [String]
        var lastID: String?
        var lastOpened: Date?
    }

    public private(set) var opened: Set<String> = []
    private var lastID: String?
    private var lastOpened: Date?

    public init() {}

    /// An unreadable value starts over.
    public init(rawValue: String) {
        guard let stored = try? JSONDecoder().decode(Stored.self, from: Data(rawValue.utf8)) else { return }
        opened = Set(stored.opened)
        lastID = stored.lastID
        lastOpened = stored.lastOpened
    }

    public var rawValue: String {
        let stored = Stored(opened: opened.sorted(), lastID: lastID, lastOpened: lastOpened)
        return (try? JSONEncoder().encode(stored)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// The lesson opened on `now`'s day, if any.
    public func openedID(on now: Date, calendar: Calendar = .current) -> String? {
        guard let lastOpened, calendar.isDate(lastOpened, inSameDayAs: now) else { return nil }
        return lastID
    }

    public mutating func open(_ lesson: TodayLesson, now: Date = Date()) {
        opened.insert(lesson.id)
        lastID = lesson.id
        lastOpened = now
    }
}
