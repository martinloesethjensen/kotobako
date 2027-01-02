import SwiftData
import SwiftUI
import VerbKit
import WidgetKit

/// Reads the shared store; the widget never writes it.
@MainActor
enum VerbLoader {
    static func verbs() -> [Verb] {
        guard let container = try? VerbModelContainer.make() else { return [] }
        let persisting = SwiftDataVerbPersisting(modelContext: ModelContext(container))
        return (try? persisting.loadAllVerbs()) ?? []
    }
}

struct VerbEntry: TimelineEntry {
    let date: Date
    /// nil while the app has not downloaded any verbs yet.
    let verb: Verb?
    var caption = "Verb of the day"
    /// Verb forms ready to review at `date`, for the medium widget.
    var reviewsDue = 0
}

struct VerbProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> VerbEntry {
        VerbEntry(date: .now, verb: .sample)
    }

    func snapshot(for configuration: VerbWidgetIntent, in context: Context) async -> VerbEntry {
        VerbEntry(date: .now, verb: await choose(for: configuration, at: .now), caption: caption(for: configuration), reviewsDue: await reviewsDue(at: .now))
    }

    func timeline(for configuration: VerbWidgetIntent, in context: Context) async -> Timeline<VerbEntry> {
        let now = Date()
        let entry = VerbEntry(date: now, verb: await choose(for: configuration, at: now), caption: caption(for: configuration), reviewsDue: await reviewsDue(at: now))
        let calendar = Calendar.current
        switch configuration.mode {
        case .verbOfTheDay:
            let midnight = calendar.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) ?? now.addingTimeInterval(3600)
            let nextMidnight = calendar.nextDate(after: midnight, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime) ?? midnight.addingTimeInterval(24 * 3600)
            // The second entry lands exactly at midnight with the next day's verb.
            let tomorrow = VerbEntry(date: midnight, verb: await choose(for: configuration, at: midnight), reviewsDue: await reviewsDue(at: midnight))
            return Timeline(entries: [entry, tomorrow], policy: .after(nextMidnight))
        case .random:
            return Timeline(entries: [entry], policy: .after(now.addingTimeInterval(3 * 3600)))
        case .pick:
            // The verb stays; more forms can be due from the next midnight.
            return Timeline(entries: [entry], policy: .after(calendar.startOfDay(for: now.addingTimeInterval(24 * 3600))))
        }
    }

    private func caption(for configuration: VerbWidgetIntent) -> String {
        switch configuration.mode {
        case .verbOfTheDay: "Verb of the day"
        case .random: "Random verb"
        // Nothing picked yet shows the verb of the day.
        case .pick: configuration.verb == nil ? "Verb of the day" : "Verb"
        }
    }

    /// How many verb forms at the visible levels are due by `date`.
    @MainActor
    private func reviewsDue(at date: Date) -> Int {
        guard let container = try? VerbModelContainer.make() else { return 0 }
        let cards = (try? SwiftDataReviewCardPersisting(modelContext: ModelContext(container)).loadAll()) ?? []
        let due = cards.filter { $0.id.deck == .verbs && $0.isDue(at: date) }
        guard !due.isEmpty else { return 0 }
        return VerbReview.reviews(due, among: VerbLoader.verbs().visible(in: LevelSettings.load())).count
    }

    /// Verbs with at least one weak pair, in their original order; the full pool when off or nothing is weak.
    /// Only attempts before the start of `date`'s day count, so the pool (and so the verb of the
    /// day) is fixed for the whole day however many quizzes are played, and the midnight entry
    /// sees yesterday's full history. Reads the history read-only.
    @MainActor
    private func favouredPool(_ verbs: [Verb], favour: Bool, at date: Date) -> [Verb] {
        guard favour, let container = try? VerbModelContainer.make() else { return verbs }
        let persisting = SwiftDataQuizHistoryPersisting(modelContext: ModelContext(container))
        let attempts = (try? persisting.loadAll()) ?? []
        let settled = attempts.before(startOfDayOf: date)
        let weak = Set(QuizProgress(attempts: settled, now: date).weakPairs(among: Set(verbs.map(\.id))).map(\.verb))
        let weakVerbs = verbs.filter { weak.contains($0.id) }
        return weakVerbs.isEmpty ? verbs : weakVerbs
    }

    @MainActor
    private func choose(for configuration: VerbWidgetIntent, at date: Date) -> Verb? {
        let allVerbs = VerbLoader.verbs()
        // Day and random picks use the visible levels; never fall back to the empty state because of levels.
        let visible = allVerbs.visible(in: LevelSettings.load())
        let verbs = visible.isEmpty ? allVerbs : visible
        let pool = configuration.mode == .pick ? verbs : favouredPool(verbs, favour: configuration.favourMisses, at: date)
        switch configuration.mode {
        case .verbOfTheDay:
            return VerbPick.verbOfTheDay(verbs: pool, on: date)
        case .random:
            var generator = SystemRandomNumberGenerator()
            return VerbPick.randomVerb(verbs: pool, using: &generator)
        case .pick:
            if let id = configuration.verb?.id, let verb = allVerbs.first(where: { $0.id == id }) {
                return verb
            }
            return VerbPick.verbOfTheDay(verbs: verbs, on: date)
        }
    }
}

struct VerbTableWidget: Widget {
    let kind = "VerbTableWidget"

    // The Lock Screen (accessory) families do not exist on macOS.
    #if os(iOS)
    private static let families: [WidgetFamily] = [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline]
    #else
    private static let families: [WidgetFamily] = [.systemSmall, .systemMedium]
    #endif

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: VerbWidgetIntent.self, provider: VerbProvider()) { entry in
            VerbWidgetView(entry: entry)
                .widgetThemed(date: entry.date)
        }
        .configurationDisplayName("Kotobako")
        .description("A verb and its key forms, from your Home or Lock Screen.")
        .supportedFamilies(Self.families)
    }
}
