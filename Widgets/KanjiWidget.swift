import SwiftData
import SwiftUI
import VerbKit
import WidgetKit

/// What the kanji widget picks from. Reads the shared store; the widget never writes it.
@MainActor
struct KanjiWidgetData {
    private let pool: [KanjiEntry]
    private let verbs: [Verb]
    private let counters: [Counter]
    private let words: [Word]

    init(source: KanjiWidgetSource) {
        let context = (try? VerbModelContainer.make()).map { ModelContext($0) }
        var mine = FavouriteKanji(
            rawValue: UserDefaults.verbKitAppGroup.string(forKey: FavouriteKanji.defaultsKey)
        ).characters
        var furigana: FuriganaDictionary?
        var cached: SyncedKanjiData?
        if let context {
            let cards = (try? SwiftDataReviewCardPersisting(modelContext: context).loadAll()) ?? []
            mine.formUnion(cards.filter { $0.id.deck == .kanji }.compactMap(\.id.subject.first))
            furigana = try? SwiftDataFuriganaPersisting(modelContext: context).loadFuriganaDictionary()
            cached = try? SwiftDataKanjiPersisting(modelContext: context).loadKanji()
            verbs = (try? SwiftDataVerbPersisting(modelContext: context).loadAllVerbs()) ?? []
            counters = (try? SwiftDataCountersPersisting(modelContext: context).loadCounters())?.counters ?? []
            words = (try? SwiftDataWordsPersisting(modelContext: context).loadWords()) ?? []
        } else {
            verbs = []
            counters = []
            words = []
        }
        pool = KanjiPick.pool(
            entries: BundledKanji.newest(cached: cached).map(KanjiDataFile.entriesWithoutStrokes) ?? [],
            mine: mine, appKanji: furigana?.kanji ?? [], onlyMine: source == .mine
        )
    }

    func entry(at date: Date, pace: KanjiWidgetPace) -> KanjiWidgetEntry {
        let kanji = DailyPick.element(of: pool, on: date, slotsPerDay: pace.slotsPerDay)
        return KanjiWidgetEntry(
            date: date, fact: kanji.map { KanjiFact(entry: $0, verbs: verbs, counters: counters, words: words) }, pace: pace
        )
    }
}

struct KanjiWidgetEntry: TimelineEntry {
    let date: Date
    /// nil when there is no kanji data to read.
    let fact: KanjiFact?
    var pace = KanjiWidgetPace.daily
}

struct KanjiWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> KanjiWidgetEntry {
        KanjiWidgetEntry(date: .now, fact: .sample)
    }

    func snapshot(for configuration: KanjiWidgetIntent, in context: Context) async -> KanjiWidgetEntry {
        await KanjiWidgetData(source: configuration.source).entry(at: .now, pace: configuration.pace)
    }

    func timeline(for configuration: KanjiWidgetIntent, in context: Context) async -> Timeline<KanjiWidgetEntry> {
        let now = Date()
        let pace = configuration.pace
        // A day of changes at least, then the moment the last entry is over.
        let starts = DailyPick.slotStarts(after: now, slotsPerDay: pace.slotsPerDay, count: pace.slotsPerDay + 1)
        let data = await KanjiWidgetData(source: configuration.source)
        var entries: [KanjiWidgetEntry] = []
        for date in [now] + starts.dropLast() {
            entries.append(await data.entry(at: date, pace: pace))
        }
        return Timeline(entries: entries, policy: starts.last.map { .after($0) } ?? .atEnd)
    }
}

struct KanjiWidget: Widget {
    let kind = "KanjiWidget"

    // The Lock Screen (accessory) families do not exist on macOS.
    #if os(iOS)
    private static let families: [WidgetFamily] = [
        .systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline,
    ]
    #else
    private static let families: [WidgetFamily] = [.systemSmall, .systemMedium]
    #endif

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: KanjiWidgetIntent.self, provider: KanjiWidgetProvider()) { entry in
            KanjiWidgetView(entry: entry)
                .widgetThemed(date: entry.date)
        }
        .configurationDisplayName("Kanji of the Day")
        .description("A kanji with its meaning and readings, on your Home or Lock Screen.")
        .supportedFamilies(Self.families)
    }
}
