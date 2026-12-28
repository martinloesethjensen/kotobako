import Foundation
import VerbKit

/// The kanji pages' and sheet's wording.
enum KanjiDisplay {
    static let credit = "Stroke data: KanjiVG, CC BY-SA 3.0 · Readings: KANJIDIC2, CC BY-SA 4.0"
    static let settingsCredit = "Kanji stroke order from KanjiVG (CC BY-SA 3.0); readings and meanings from KANJIDIC2 (EDRDG, CC BY-SA 4.0)."

    /// "9 strokes · Grade 2"; "Secondary school" for grade 8; strokes only without a grade.
    static func strokeSummary(_ entry: KanjiEntry) -> String {
        let count = entry.strokes.count
        let strokes = count == 1 ? "1 stroke" : "\(count) strokes"
        return entry.grade == nil ? strokes : "\(strokes) · \(gradeTitle(entry.grade))"
    }

    /// "Grade 2", "Secondary school", or "Other" for a kanji outside the school lists.
    static func gradeTitle(_ grade: Int?) -> String {
        switch grade {
        case let grade? where (1...6).contains(grade): "Grade \(grade)"
        case 8?: "Secondary school"
        default: "Other"
        }
    }

    /// Before a counted word's counter: "Counted with 週間".
    static let countedWith = "Counted with"

    static func count(_ count: Int) -> String {
        "\(count.formatted()) kanji"
    }

    static func scopeTitle(appOnly: Bool) -> String {
        appOnly ? "In the app" : "All kanji"
    }

    /// Under the list's title: "447 kanji used in the app", "12 favourite kanji", "2,136 kanji".
    static func listSummary(_ count: Int, filter: KanjiListFilter) -> String {
        if filter.practisingOnly {
            return "\(self.count(count)) you practise\(filter.favouritesOnly ? ", favourites only" : "")"
        }
        if filter.favouritesOnly { return "\(count.formatted()) favourite kanji" }
        return filter.appOnly ? "\(self.count(count)) used in the app" : self.count(count)
    }

    // MARK: Readings

    /// Every reading but `matched` on one line, on readings first. None is left out: the data does not say
    /// which are common, so cutting the list could drop た(べる) and keep く(う).
    static func readings(_ entry: KanjiEntry, except matched: String?) -> String {
        joined((entry.on + entry.kun).filter { KanjiReading.display($0) != matched })
    }

    /// `readings` (KANJIDIC2 notation) as shown, each once: "く(う)・た(べる)".
    static func joined(_ readings: [String]) -> String {
        distinct(readings.map(KanjiReading.display)).map(unbroken).joined(separator: "・")
    }

    /// `readings` for the voice, whole and with a pause between: "くう、たべる".
    static func spoken(_ readings: [String]) -> String {
        distinct(readings.map { $0.filter { $0 != "." && $0 != "-" } }).joined(separator: "、")
    }

    /// `text` with word joiners between its characters, so a line breaks after the ・ between readings and
    /// never inside one (た(べ / る)). A `Text` can do this and still cut off with "…", unlike `JapaneseText`.
    static func unbroken(_ text: String) -> String {
        text.map(String.init).joined(separator: "\u{2060}")
    }

    private static func distinct(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }

    // MARK: Practice

    static func stage(_ stage: ReviewStage) -> String {
        switch stage {
        case .new: "New"
        case .learning: "Learning"
        case .gettingThere: "Getting there"
        case .known: "Known"
        }
    }

    /// When a card comes back: "now", "tomorrow", "in 3 days", "in 2 weeks", "in 3 months".
    static func when(_ due: Date, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)
        ).day ?? 0
        return switch days {
        case ..<1: "now"
        case 1: "tomorrow"
        case 7: "in 1 week"
        case let days where days < 30 && days % 7 == 0: "in \(days / 7) weeks"
        case 30: "in 1 month"
        case let days where days % 30 == 0: "in \(days / 30) months"
        default: "in \(days) days"
        }
    }

    static func ask(_ ask: KanjiAsk) -> String {
        ask == .meaning ? "Type a meaning" : "Type a reading"
    }

    static func fieldLabel(_ ask: KanjiAsk) -> String {
        ask == .meaning ? "Meaning, in English" : "Reading, on or kun"
    }

    /// Shown instead of a mistake for text that can't be an answer.
    static func unreadable(_ ask: KanjiAsk) -> String {
        ask == .meaning ? "This one asks for the meaning, in English." : "Type the whole reading, in kana or romaji."
    }

    static func missTitle(_ answer: KanjiPracticeModel.Answer, _ question: KanjiPracticeModel.Question) -> String {
        guard !answer.text.isEmpty else { return "Here it is" }
        guard question.ask == .reading else { return "Not quite" }
        let kanji = String(question.character)
        let typed = Romaji.finished(answer.text) ?? answer.text
        guard let other = answer.mixedUpWith else { return "\(typed) isn’t a reading of \(kanji)" }
        return "\(typed) is a reading of \(String(other)), not \(kanji)"
    }

    static func directionPhrase(_ direction: StrokeDirection) -> String {
        switch direction {
        case .right: "goes left to right"
        case .downRight: "goes down to the right"
        case .down: "goes straight down"
        case .downLeft: "goes down to the left"
        case .left: "goes right to left"
        case .upLeft: "goes up to the left"
        case .up: "goes straight up"
        case .upRight: "goes up to the right"
        }
    }

    static func strokePosition(_ step: Int, of count: Int) -> String {
        "Stroke \(step) of \(count)"
    }

    static func traceHint(_ direction: StrokeDirection) -> String {
        "Start at the red dot. This stroke \(directionPhrase(direction))."
    }

    static func reversed(_ direction: StrokeDirection) -> String {
        "Other way round: this stroke \(directionPhrase(direction)). Try again."
    }

    static func wrongPlace(_ step: Int) -> String {
        "That is not stroke \(step). Start at the red dot."
    }

    static func finished(_ count: Int) -> String {
        count == 1 ? "The stroke is right." : "All \(count) strokes in order."
    }
}
