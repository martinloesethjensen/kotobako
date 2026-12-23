import SwiftUI
import VerbKit

/// The words the course screens put around the data's courses.
enum CourseWording {
    /// The author's public name with their role, or the role alone, as the author chose.
    static func credit(_ credit: CourseCredit) -> String {
        let role = switch credit.role {
        case .teacher: (named: "Teacher", alone: "A teacher")
        case .native: (named: "Native speaker", alone: "A native speaker")
        case .owner: (named: "Owner", alone: "The owner")
        case .other: (named: "Reviewer", alone: "A reviewer")
        }
        guard let name = credit.name, !name.isEmpty else { return role.alone }
        return "\(name) · \(role.named)"
    }

    /// Inside a sentence, so a nameless author is "a teacher", not "A teacher".
    static func copied(_ source: CopiedFrom) -> String {
        "Copied from “\(source.title)” by \(authorInSentence(source.author))"
    }

    /// The author's name, or their role as it reads mid-sentence.
    static func authorInSentence(_ author: CourseCredit) -> String {
        if let name = author.name, !name.isEmpty { return name }
        let alone = credit(author)
        return alone.prefix(1).lowercased() + alone.dropFirst()
    }

    static func lessonCount(_ count: Int) -> String {
        count == 1 ? "1 lesson" : "\(count) lessons"
    }

    static func textbookLessons(_ book: Textbook) -> String {
        "Lessons \(book.firstLesson)–\(book.lessons) · Grammar by lesson number"
    }

    static func itemCount(_ count: Int) -> String {
        count == 1 ? "1 item" : "\(count) items"
    }

    /// A kind as a filter chip's title.
    static func plural(_ kind: ItemKind) -> String {
        switch kind {
        case .verb: "Verbs"
        case .word: "Words"
        case .grammar: "Grammar"
        case .counter: "Counters"
        case .example: "Examples"
        }
    }

    /// One item's kind, over it in the lesson editor.
    static func singular(_ kind: ItemKind) -> String {
        switch kind {
        case .verb: "Verb"
        case .word: "Word"
        case .grammar: "Grammar"
        case .counter: "Counter"
        case .example: "Example"
        }
    }

    /// "3 verbs", "1 grammar".
    static func count(_ count: Int, of kind: ItemKind) -> String {
        "\(count) \((count == 1 ? singular(kind) : plural(kind)).lowercased())"
    }

    /// "3 verbs · 1 word · 2 examples", kinds without items left out; "No items" for an empty lesson.
    static func counts(_ items: [ItemRef]) -> String {
        let parts = ItemKind.allCases.compactMap { kind in
            let count = items.filter { $0.kind == kind }.count
            return count == 0 ? nil : Self.count(count, of: kind)
        }
        // A no-break space before the dot, so a line that wraps never starts with it.
        return parts.isEmpty ? "No items" : parts.joined(separator: "\u{00A0}· ")
    }

    /// "Kenji's note", or "A teacher's note" for a nameless author.
    static func noteTitle(_ author: CourseCredit?) -> String {
        guard let author else { return "The author's note" }
        guard let name = author.name, !name.isEmpty else { return "\(credit(author))'s note" }
        return "\(name)'s note"
    }

    /// "3 of 12 lessons done · Next: Morning routine".
    static func progress(done: Int, of total: Int, next: String?) -> String {
        let progress = "\(done) of \(lessonCount(total)) done"
        return next.map { "\(progress) · Next: \($0)" } ?? progress
    }

    /// "Verb forms · 3 verbs": a quiz and the lesson's items it asks about.
    static func practice(_ option: LessonPracticeOption) -> String {
        switch option {
        case let .verbForms(verbs): "Verb forms · \(count(verbs.count, of: .verb))"
        case let .particles(grammar, verbs):
            (["Particles"] + [(grammar.count, ItemKind.grammar), (verbs.count, .verb)]
                .filter { $0.0 > 0 }.map { count($0.0, of: $0.1) }).joined(separator: " · ")
        case let .connections(grammar): "Connections · \(count(grammar.count, of: .grammar))"
        case let .counters(counters): "Counters · \(count(counters.count, of: .counter))"
        }
    }

    static func startCaption(_ lessons: Int) -> String {
        lessons == 1
            ? "Its 1 lesson goes into My course, where you can edit it."
            : "Its \(lessons) lessons go into My course, where you can edit them."
    }

    static func addDetail(adding: Int, to lessons: Int) -> String {
        let verb = adding == 1 ? "comes" : "come"
        return "The course's \(lessonCount(adding)) \(verb) after your \(lessons). Nothing you have changes."
    }

    static func startOverDetail(_ lessons: Int) -> String {
        let removed = lessons == 1
            ? "Your 1 lesson and your edits to it are removed."
            : "Your \(lessons) lessons and your edits to them are removed."
        return "\(removed) Quiz history, favourites and the Word Bank stay."
    }

    /// "Genki I, First steps and your own lessons".
    static func sources(_ titles: [String], hasOwnLessons: Bool) -> String {
        let all = titles + (hasOwnLessons ? ["your own lessons"] : [])
        guard let last = all.last, all.count > 1 else { return all.first ?? "" }
        return "\(all.dropLast().joined(separator: ", ")) and \(last)"
    }

    /// A course's `since` date (`yyyy-MM-dd`) as "10 November 2026"; as written if unreadable.
    static func since(_ date: String) -> String {
        format(date, as: "d MMMM yyyy") ?? date
    }

    private static func format(_ day: String, as pattern: String) -> String? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: day) else { return nil }
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    /// The picker's footnote for the newest course's `since` date (`yyyy-MM-dd`); nil if unreadable.
    static func dataDate(_ release: String, isOffline: Bool) -> String? {
        guard let day = format(release, as: "d MMMM") else { return nil }
        return isOffline
            ? "Offline. Courses from the \(day) data; new ones come with the next update."
            : "Courses from the \(day) data."
    }
}

#Preview("Credits") {
    let credits = [CreditRole.teacher, .native, .owner, .other].flatMap { role in
        [CourseCredit(name: "Kenji", role: role), CourseCredit(name: nil, role: role)]
    }
    return List {
        ForEach(credits, id: \.self) { credit in
            Text(CourseWording.credit(credit))
            Text(CourseWording.copied(CopiedFrom(title: "First steps", author: credit)))
        }
    }
}
