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

    static func pickerIntro(isAdding: Bool) -> String {
        isAdding
            ? "Pick what to add to My course. You can add it after your lessons or start over with it."
            : "Pick where My course starts. You can rename, reorder and edit every lesson afterwards."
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

    static func addDetail(adding: Int, to lessons: Int, noun: String) -> String {
        let verb = adding == 1 ? "comes" : "come"
        return "The \(noun)'s \(lessonCount(adding)) \(verb) after your \(lessonCount(lessons)). Nothing you have changes."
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

    /// A `yyyy-MM-dd` date as "10 November"; as written if unreadable.
    static func day(_ date: String) -> String {
        format(date, as: "d MMMM") ?? date
    }

    // MARK: - My course

    /// A textbook under "Started from": "Textbook · 12 lessons · grammar by lesson number".
    static func textbookSource(_ book: Textbook) -> String {
        "Textbook · \(lessonCount(book.lessons - book.firstLesson + 1)) · grammar by lesson number"
    }

    /// A course under "Started from": "Kenji · Teacher · 10 lessons".
    static func courseSource(_ course: CatalogueCourse) -> String {
        "\(credit(course.author)) · \(lessonCount(course.lessons.count))"
    }

    /// "3 of 10 done", at the end of a group's heading.
    static func groupProgress(_ lessons: [CourseLesson]) -> String {
        "\(lessons.filter(\.isDone).count) of \(lessons.count) done"
    }

    /// Over the lessons that became the learner's own.
    static func origin(_ origin: CourseOrigin) -> String {
        "From \(origin.title), by \(authorInSentence(origin.author))"
    }

    static let courseLessonsFootnote = "Course lessons follow their course. When it updates with the app's data, "
        + "your edits and done marks stay, and the changes come in on top."

    // MARK: - Updates

    static func updated(_ course: String) -> String { "\(course) was updated" }

    /// "Kenji added a lesson and changed three. Your edits and done marks are kept."
    static func updateSummary(_ changes: CourseChanges, author: CourseCredit) -> String {
        var parts: [String] = []
        /// The first part names the lessons; later ones only count them.
        func add(_ verb: String, _ count: Int) {
            guard count > 0 else { return }
            if parts.isEmpty {
                parts.append(count == 1 ? "\(verb) a lesson" : "\(verb) \(number(count)) lessons")
            } else {
                parts.append("\(verb) \(number(count))")
            }
        }
        add("added", changes.newLessons.count)
        add("changed", changes.changed.count)
        // "took out one" could be read as one of those just named.
        if changes.removedLessons.count == 1 {
            parts.append("took out a lesson")
        } else {
            add("took out", changes.removedLessons.count)
        }
        let did = parts.count > 1
            ? "\(parts.dropLast().joined(separator: ", ")) and \(parts[parts.count - 1])" : parts.first ?? ""
        return "\(authorAtStart(author)) \(did). Your edits and done marks are kept."
    }

    /// The author's name, or their role as it starts a sentence.
    private static func authorAtStart(_ author: CourseCredit) -> String {
        if let name = author.name, !name.isEmpty { return name }
        return credit(author)
    }

    /// In words up to ten.
    private static func number(_ count: Int) -> String {
        let words = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]
        return words.indices.contains(count) ? words[count] : "\(count)"
    }

    private static func newItems(_ count: Int) -> String {
        count == 1 ? "1 new item" : "\(count) new items"
    }

    /// A marked lesson's second line, instead of its counts; nil when the marker has nothing to count.
    /// `number` is the lesson's place in its course.
    static func marker(_ marker: LessonMarker, items: Int, number: Int?, author: CourseCredit?) -> String? {
        switch marker {
        case .new:
            return [number.map { "Lesson \($0)" }, itemCount(items)].compactMap(\.self).joined(separator: " · ")
        case let .updated(addedSinceDone, addedCount, learnerKeptRemoved):
            var parts: [String] = []
            if addedSinceDone > 0 {
                parts.append("\(addedSinceDone) new since you finished it")
            } else if addedCount > 0 {
                parts.append(newItems(addedCount))
            }
            if learnerKeptRemoved > 0 {
                let by = author.map(authorInSentence) ?? "the author"
                parts.append("\(learnerKeptRemoved) taken out by \(by); your copy stays")
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    // MARK: - What changed

    static func whatChangedIntro(course: CatalogueCourse, startedOn: String?) -> String {
        startedOn.map { "\(course.title). You started it on \(day($0))." } ?? "\(course.title)."
    }

    /// "Lesson 3 · 買い物"; `number` is nil for a lesson its course no longer has.
    static func whatChangedHeading(number: Int?, title: String) -> String {
        "\(number.map { "Lesson \($0)" } ?? "Lesson") · \(title)"
    }

    /// On its own line under the heading: "New", "You marked it done", "New · you marked it done".
    static func whatChangedStatus(isNew: Bool, isDone: Bool) -> String? {
        switch (isNew, isDone) {
        case (true, true): "New · you marked it done"
        case (true, false): "New"
        case (false, true): "You marked it done"
        case (false, false): nil
        }
    }

    static let whatChangedTakenOut = "Taken out"

    static func stillDone(newItems count: Int) -> String {
        "Still marked done. Open it if you want to look at the new \(count == 1 ? "item" : "items")."
    }

    /// Under an item the author took out that the learner had added.
    static func keptItem(author: CourseCredit) -> String {
        "\(authorAtStart(author)) took it out. You had added it yourself, so it stays in your lesson."
    }

    static let lessonRenamed = "The lesson has a new name."

    static func removedLesson(isKept: Bool) -> String {
        isKept ? "It's one of your own lessons now." : "It's no longer in My course."
    }

    static let whatChangedFootnote = "Updates never touch your quiz history, favourites or Word Bank. "
        + "A lesson you deleted from My course stays deleted."

    // MARK: - Withdrawal

    static func withdrawn(_ course: String) -> String { "\(course) is no longer offered" }

    static func withdrawnDetail(_ lessons: Int) -> String {
        lessons == 1
            ? "Its 1 lesson stays in My course as your own, with everything you marked done. It won't get updates."
            : "Its \(lessons) lessons stay in My course as your own, with everything you marked done. They won't get updates."
    }

    /// An old link to a course that is gone.
    static func noLongerOffered(_ course: String?) -> String {
        "\(course ?? "This course") isn't in the app any more. If you started it, its lessons are in My course."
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
