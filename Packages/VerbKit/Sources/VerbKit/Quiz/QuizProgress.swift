import Foundation

public struct WeakPair: Equatable, Sendable {
    public let verb: String
    public let formID: String
    public let weakness: Double
}

public struct DayCount: Equatable, Sendable {
    /// Start of the day in the progress's calendar.
    public let day: Date
    public let answered: Int
}

public struct WeakVerb: Equatable, Sendable {
    public let verb: String
    public let weakness: Double
}

public struct WeakForm: Equatable, Sendable {
    public let formID: String
    public let label: String
    public let weakness: Double
}

public struct WeakCounterPair: Equatable, Sendable {
    public let counterID: String
    public let number: CounterNumber
    public let weakness: Double
}

public struct WeakCounter: Equatable, Sendable {
    public let counterID: String
    public let weakness: Double
}

/// Weakness, streaks and statistics derived from the quiz history. Pure: no I/O;
/// the calendar and "now" are injected.
///
/// Weakness of a (verb, form) pair: its most recent 5 attempts, newest first, get
/// weights 5, 4, 3, 2, 1; weakness = weight of misses (wrong or timed out) / weight
/// of all attempts in the window. A pair is weak when weakness > 0.
/// - A pair with fewer than 5 attempts uses all of them, weights 5, 4, 3... from newest.
/// - Attempts are ordered by date; attempts with identical dates keep input order,
///   the later one in `attempts` counting as newer (the store appends chronologically).
/// - Ranking: weakness descending, then newest attempt date descending, then verb and
///   form id ascending.
///
/// Streak: a calendar day counts when it has at least one answered (correct or wrong)
/// attempt. One missed day in any seven is a rest day: it doesn't count, and doesn't break the streak.
/// The current streak ends today, or yesterday (or the day before, when yesterday was a rest day) when
/// today has none yet.
/// Attempts dated after `now` never extend the current streak (it is anchored on
/// today) but still count toward the best streak.
public struct QuizProgress: Sendable {
    private static let window = 5


    public let weakPairs: [WeakPair]
    public let weakCounterPairs: [WeakCounterPair]
    public let weakestCounters: [WeakCounter]
    public let currentStreak: Int
    public let bestStreak: Int
    public let totalAnswered: Int
    public let accuracy: Double?
    public let last7Days: [DayCount]
    public let weakestVerbs: [WeakVerb]
    public let weakestForms: [WeakForm]
    public let hasHistory: Bool
    /// The mistake that dominates recent tagged wrong answers, if enough of them agree.
    public let confusion: QuizConfusion?

    public init(attempts: [QuizAttempt], calendar: Calendar = .current, now: Date = Date()) {
        hasHistory = !attempts.isEmpty
        confusion = QuizConfusion.dominant(in: attempts)

        // Weakness. Connection and counter answers count toward streaks and totals below, but weak
        // spots are verb and form pairs, which a connection (a word and a pattern) or a counter
        // question is not. Counter readings get their own pairs.
        let verbPairs = Self.pairWeakness(attempts) { $0.kind.isVerbQuestion }
            .sorted { Self.ranksBefore($0, $1) }
        weakPairs = verbPairs.map { WeakPair(verb: $0.subject, formID: $0.formID, weakness: $0.weakness) }

        // Numbers above 10 count too (the Bigger numbers quiz); ordered 1 to 10, then 何, then the rest by value.
        func order(_ key: String) -> Int {
            guard let number = CounterNumber(key: key) else { return Int.max }
            return CounterNumber.allCases.firstIndex(of: number) ?? 100 + number.sortValue
        }
        let counterPairs = Self.pairWeakness(attempts) { $0.kind == .counterReading }
            .filter { CounterNumber(key: $0.formID) != nil }
            .sorted { a, b in
                if a.weakness != b.weakness { return a.weakness > b.weakness }
                if a.newest != b.newest { return a.newest > b.newest }
                if a.subject != b.subject { return a.subject < b.subject }
                return order(a.formID) < order(b.formID)
            }
        weakCounterPairs = counterPairs.compactMap { entry in
            CounterNumber(key: entry.formID).map {
                WeakCounterPair(counterID: entry.subject, number: $0, weakness: entry.weakness)
            }
        }
        var counterSums: [String: Double] = [:]
        for pair in weakCounterPairs { counterSums[pair.counterID, default: 0] += pair.weakness }
        weakestCounters = counterSums
            .map { WeakCounter(counterID: $0.key, weakness: $0.value) }
            .sorted { $0.weakness != $1.weakness ? $0.weakness > $1.weakness : $0.counterID < $1.counterID }
            .prefix(5).map { $0 }

        // Answered counts per day, streaks, totals.
        let answered = attempts.filter { $0.outcome.isAnswered }
        totalAnswered = answered.count
        let correct = answered.filter { $0.outcome == .correct }.count
        accuracy = answered.isEmpty ? nil : Double(correct) / Double(answered.count)

        var perDay: [Date: Int] = [:]
        for a in answered { perDay[calendar.startOfDay(for: a.date), default: 0] += 1 }

        let today = calendar.startOfDay(for: now)
        (currentStreak, bestStreak) = Self.streaks(days: perDay.keys.sorted(), today: today, calendar: calendar)

        last7Days = (0..<7).reversed().compactMap { back in
            Self.shifted(today, by: -back, calendar).map {
                DayCount(day: $0, answered: perDay[$0] ?? 0)
            }
        }

        // Weakest verbs and forms.
        var verbSums: [String: Double] = [:]
        var formSums: [String: Double] = [:]
        for p in weakPairs {
            verbSums[p.verb, default: 0] += p.weakness
            formSums[p.formID, default: 0] += p.weakness
        }
        weakestVerbs = verbSums
            .map { WeakVerb(verb: $0.key, weakness: $0.value) }
            .sorted { $0.weakness != $1.weakness ? $0.weakness > $1.weakness : $0.verb < $1.verb }
            .prefix(5).map { $0 }
        let labels = Dictionary(QuizForm.all.map { ($0.id, $0.label) }, uniquingKeysWith: { a, _ in a })
        weakestForms = formSums
            .map { WeakForm(formID: $0.key, label: labels[$0.key] ?? $0.key, weakness: $0.value) }
            .sorted { $0.weakness != $1.weakness ? $0.weakness > $1.weakness : $0.formID < $1.formID }
            .prefix(5).map { $0 }
    }

    /// One (subject, form) pair's weakness over its attempts, newest attempt date and all.
    private struct PairWeakness {
        let subject: String
        let formID: String
        let weakness: Double
        let newest: Date
    }

    /// The pairs with a miss in their window, from the attempts `include` accepts, unsorted.
    private static func pairWeakness(_ attempts: [QuizAttempt], where include: (QuizAttempt) -> Bool) -> [PairWeakness] {
        struct Key: Hashable { let subject: String; let formID: String }
        var byPair: [Key: [(attempt: QuizAttempt, index: Int)]] = [:]
        for (i, a) in attempts.enumerated() where include(a) {
            byPair[Key(subject: a.subject, formID: a.formID), default: []].append((a, i))
        }
        var result: [PairWeakness] = []
        for (key, list) in byPair {
            let newestFirst = list.sorted {
                $0.attempt.date != $1.attempt.date ? $0.attempt.date > $1.attempt.date : $0.index > $1.index
            }.prefix(window)
            var missWeight = 0, totalWeight = 0
            for (offset, entry) in newestFirst.enumerated() {
                let weight = window - offset
                totalWeight += weight
                if entry.attempt.outcome.isMiss { missWeight += weight }
            }
            guard missWeight > 0 else { continue }
            result.append(PairWeakness(
                subject: key.subject, formID: key.formID,
                weakness: Double(missWeight) / Double(totalWeight),
                newest: newestFirst[newestFirst.startIndex].attempt.date))
        }
        return result
    }

    /// Weakness descending, then newest attempt date descending, then subject and form id ascending.
    private static func ranksBefore(_ a: PairWeakness, _ b: PairWeakness) -> Bool {
        if a.weakness != b.weakness { return a.weakness > b.weakness }
        if a.newest != b.newest { return a.newest > b.newest }
        if a.subject != b.subject { return a.subject < b.subject }
        return a.formID < b.formID
    }

    /// `days` is sorted and holds the starts of the days that count.
    private static func streaks(days: [Date], today: Date, calendar: Calendar) -> (current: Int, best: Int) {
        func canRest(on missed: Date, after rest: Date?) -> Bool {
            guard let rest, let free = shifted(rest, by: 7, calendar) else { return true }
            return free <= missed
        }
        var best = 0, run = 0
        var previous: Date?, rest: Date?
        // The run as it stood on the last day up to today.
        var latest: (run: Int, day: Date, rest: Date?)?
        for day in days {
            let next = previous.flatMap { shifted($0, by: 1, calendar) }
            if next == day {
                run += 1
            } else if let next, shifted(next, by: 1, calendar) == day, canRest(on: next, after: rest) {
                run += 1
                rest = next
            } else {
                run = 1
                rest = nil
            }
            best = max(best, run)
            previous = day
            if day <= today { latest = (run, day, rest) }
        }
        guard let latest, let yesterday = shifted(today, by: -1, calendar) else { return (0, best) }
        let isAlive = latest.day >= yesterday
            || (shifted(latest.day, by: 1, calendar) == yesterday && canRest(on: yesterday, after: latest.rest))
        return (isAlive ? latest.run : 0, best)
    }

    /// The start of the day `days` away from `day`. Re-anchored with `startOfDay` because
    /// in zones where a DST change skips local midnight, adding a day lands on 01:00.
    private static func shifted(_ day: Date, by days: Int, _ calendar: Calendar) -> Date? {
        calendar.date(byAdding: .day, value: days, to: day).map { calendar.startOfDay(for: $0) }
    }

    /// The weak counter pairs whose counter is in `counters`, in the same order.
    public func weakCounterPairs(among counters: Set<String>) -> [WeakCounterPair] {
        weakCounterPairs.filter { counters.contains($0.counterID) }
    }

    /// The weak pairs whose verb is in `verbs`, in the same order.
    public func weakPairs(among verbs: Set<String>) -> [WeakPair] {
        weakPairs.filter { verbs.contains($0.verb) }
    }
}
