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
