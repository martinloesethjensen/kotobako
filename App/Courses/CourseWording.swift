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
        let author: String
        if let name = source.author.name, !name.isEmpty {
            author = name
        } else {
            let alone = credit(source.author)
            author = alone.prefix(1).lowercased() + alone.dropFirst()
        }
        return "Copied from “\(source.title)” by \(author)"
    }

    static func lessonCount(_ count: Int) -> String {
        count == 1 ? "1 lesson" : "\(count) lessons"
    }

    static func textbookLessons(_ book: Textbook) -> String {
        "Lessons \(book.firstLesson)–\(book.lessons) · Grammar by lesson number"
    }

    /// The picker's footnote for the newest course's `since` date (`yyyy-MM-dd`); nil if unreadable.
    static func dataDate(_ release: String, isOffline: Bool) -> String? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: release) else { return nil }
        formatter.dateFormat = "d MMMM"
        let day = formatter.string(from: date)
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
