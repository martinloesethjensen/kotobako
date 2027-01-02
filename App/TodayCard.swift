import SwiftUI
import VerbKit

/// What the Today card shows, worked out by `RootView`.
struct TodayContent {
    struct Reviews: Identifiable {
        let deck: ReviewDeck
        let count: Int
        var id: ReviewDeck { deck }
    }

    /// The decks with something due, in the order they are started.
    var reviews: [Reviews]
    /// When the next review comes back, when nothing is due now.
    var nextDue: Date?
    var lesson: TodayLesson?
    /// The lesson was opened today.
    var lessonOpened: Bool
    var verb: Verb?
    var counter: Counter?

    /// Nothing left to review, and the day's lesson opened.
    var isDone: Bool { reviews.isEmpty && (lessonOpened || lesson == nil) }
}

enum TodayAction {
    case reviews, lesson(TodayLesson), verb(Verb), counter(Counter)
}

/// The day's plan at the top of the Verbs tab: what is due, one new lesson, and the verb and counter of the
/// day. Once the reviews and the lesson are done it shrinks to a line that says so.
struct TodayCard: View {
    static let shownKey = "today.shown"

    let content: TodayContent
    let onAction: (TodayAction) -> Void
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader("Today")
            if content.isDone {
                done
            } else {
                reviews
                if let lesson = content.lesson { lessonRow(lesson) }
            }
            ofTheDay
        }
        .padding(.vertical, 6)
    }

    private var done: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            tick
            VStack(alignment: .leading, spacing: 2) {
                Text("Done for today").font(.body.weight(.semibold)).foregroundStyle(palette.ink)
                if let next { muted(next) }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var tick: some View {
        Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.good).accessibilityHidden(true)
    }

    private var next: String? {
        content.nextDue.map { "Next reviews \(KanjiDisplay.when($0))" }
    }

    private func muted(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(palette.muted)
    }

    // MARK: Reviews

    @ViewBuilder private var reviews: some View {
        if content.reviews.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                tick
                VStack(alignment: .leading, spacing: 2) {
                    Text("No reviews now").font(.body.weight(.semibold)).foregroundStyle(palette.ink)
                    muted(next ?? "What you miss in a quiz comes back here.")
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            // The button moves under the text when they don't fit side by side (large text).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    due.fixedSize()
                    Spacer(minLength: 0)
                    start.fixedSize()
                }
                VStack(alignment: .leading, spacing: 10) {
                    due
                    start
                }
            }
        }
    }

    private var due: some View {
        let count = content.reviews.reduce(0) { $0 + $1.count }
        return VStack(alignment: .leading, spacing: 2) {
            Text(count == 1 ? "1 review due" : "\(count) reviews due")
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.ink)
            // One deck a line: a list on one line gets cut off as soon as there are three.
            ForEach(content.reviews) { muted(Self.label($0)) }
        }
        .accessibilityElement(children: .combine)
    }

    private var start: some View {
        Button("Start") { onAction(.reviews) }
            .buttonStyle(.paperInline)
            .accessibilityHint(content.reviews.first.map { "Starts with \(Self.label($0))" } ?? "")
    }

    private static func label(_ reviews: TodayContent.Reviews) -> String {
        let count = reviews.count
        return switch reviews.deck {
        case .verbs: count == 1 ? "1 verb form" : "\(count) verb forms"
        case .counters: count == 1 ? "1 counter" : "\(count) counters"
        case .connections: count == 1 ? "1 connection" : "\(count) connections"
        case .kanji: KanjiDisplay.count(count)
        }
    }

    // MARK: New

    private func lessonRow(_ lesson: TodayLesson) -> some View {
        Button { onAction(.lesson(lesson)) } label: {
            HStack(spacing: 10) {
                if content.lessonOpened { tick }
                VStack(alignment: .leading, spacing: 2) {
                    muted(Self.source(lesson))
                    JapaneseText(Self.title(lesson))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.ink)
                }
                Spacer(minLength: 0)
                RowChevron()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(content.lessonOpened ? "Opened today" : "")
    }

    private static func source(_ lesson: TodayLesson) -> String {
        switch lesson {
        case .course: "New · next in your course"
        case let .grammar(point): ["New", point.jlpt.map { "\($0.rawValue) lesson" } ?? "lesson"].joined(separator: " · ")
        }
    }

    private static func title(_ lesson: TodayLesson) -> String {
        switch lesson {
        case let .course(lesson): lesson.name
        case let .grammar(point): point.title
        }
    }

    // MARK: Of the day

    private var ofTheDay: some View {
        HStack(alignment: .top, spacing: 10) {
            if let verb = content.verb {
                pick("Verb of the day", units: verb.dictionaryUnits, meaning: verb.meaning) { onAction(.verb(verb)) }
            }
            if let counter = content.counter {
                pick("Counter of the day", units: counter.headwordUnits, meaning: counter.shortMeaning) { onAction(.counter(counter)) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func pick(_ title: String, units: [TextUnit], meaning: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption).foregroundStyle(palette.muted)
                Spacer(minLength: 0)
                JapaneseText(units: units).font(.headword(.title3)).foregroundStyle(palette.ink)
                Text(meaning).font(.footnote).foregroundStyle(palette.muted).lineLimit(2)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.rule, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}
