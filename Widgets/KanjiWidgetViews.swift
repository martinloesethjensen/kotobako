import SwiftUI
import VerbKit
import WidgetKit

struct KanjiWidgetView: View {
    @Environment(\.palette) private var palette
    let entry: KanjiWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let fact = entry.fact {
            content(fact)
                .widgetURL(Route.kanji(fact.entry.character).url)
                .containerBackground(for: .widget) { WidgetTheme.background(isHome: isHome, palette: palette) }
        } else {
            WidgetEmptyState(message: "Open Kotobako to load kanji", isHome: isHome, isInline: isInline)
                .containerBackground(for: .widget) { WidgetTheme.background(isHome: isHome, palette: palette) }
        }
    }

    private var isHome: Bool { family == .systemSmall || family == .systemMedium }

    #if os(iOS)
    private var isInline: Bool { family == .accessoryInline }
    #else
    private var isInline: Bool { false }
    #endif

    @ViewBuilder private func content(_ fact: KanjiFact) -> some View {
        switch family {
        case .systemMedium:
            HStack(alignment: .top, spacing: 14) {
                headword(fact, showsReadings: false).frame(width: 116)
                details(fact)
            }
            // Two rows, a word and its meaning don't fit the fixed height at larger sizes.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        #if os(iOS)
        case .accessoryRectangular:
            rectangular(fact)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                glyph(fact, size: 34)
            }
        case .accessoryInline:
            Text("\(String(fact.entry.character)) \(fact.entry.meanings.first ?? "")\(firstReading(fact).map { " · \($0)" } ?? "")")
        #endif
        default:
            headword(fact, showsReadings: true)
        }
    }

    private func glyph(_ fact: KanjiFact, size: CGFloat) -> some View {
        Text(String(fact.entry.character))
            .font(.widgetHeadword(size))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .widgetAccentable()
    }

    /// The reading to learn first: the example word's, or an on reading for a kanji without kun readings.
    /// Without brackets (たべる): the inline widget sets a gap before "(".
    private func firstReading(_ fact: KanjiFact) -> String? {
        (fact.kun.first ?? fact.entry.on.first).map { KanjiReading.spoken([$0]) }
    }

    // MARK: Home Screen

    private func headword(_ fact: KanjiFact, showsReadings: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            WidgetCaption(text: entry.pace == .daily ? "Kanji of the day" : "Kanji", color: palette.muted)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            glyph(fact, size: 56).foregroundStyle(palette.ink)
            Spacer(minLength: 0)
            Text(fact.entry.meanings.joined(separator: ", "))
                .font(.subheadline.weight(.semibold)).foregroundStyle(palette.ink)
                .lineLimit(2).minimumScaleFactor(0.8)
            if showsReadings {
                readings(fact.kun + fact.entry.on, lines: 1).font(.caption).foregroundStyle(palette.muted)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func details(_ fact: KanjiFact) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Without an example word the readings take its room, over two lines each.
            if !fact.kun.isEmpty { row("Kun", fact.kun, lines: fact.word == nil ? 2 : 1) }
            if !fact.entry.on.isEmpty { row("On", fact.entry.on, lines: fact.word == nil ? 2 : 1) }
            Spacer(minLength: 0)
            if let word = fact.word {
                VStack(alignment: .leading, spacing: 1) {
                    WidgetRubyLine(
                        units: FuriganaSetting.isOn() ? word.units : [TextUnit(text: word.text)],
                        sizes: [20, 17, 14], color: palette.ink, readingColor: palette.muted
                    )
                    Text(word.meaning).font(.caption).foregroundStyle(palette.muted)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ title: String, _ values: [String], lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption2).foregroundStyle(palette.muted)
            if lines == 1 {
                readings(values, lines: 1).font(.callout).foregroundStyle(palette.ink)
            } else {
                // `ViewThatFits` picks by one line's width, so wrapped readings are drawn whole.
                Text("\(KanjiReading.joined(values))")
                    .lineLimit(lines).font(.callout).foregroundStyle(palette.ink)
                    .accessibilityLabel(KanjiReading.spoken(values))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func readings(_ values: [String], lines: Int) -> some View {
        // As many whole readings as fit, never one cut inside: た(べる)・く(…
        ViewThatFits(in: .horizontal) {
            ForEach((1...max(values.count, 1)).reversed(), id: \.self) { count in
                // Interpolated: see `KanjiReading.joined`.
                Text("\(KanjiReading.joined(Array(values.prefix(count))))").lineLimit(lines)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(KanjiReading.spoken(values))
    }

    // MARK: Lock Screen

    #if os(iOS)
    private func rectangular(_ fact: KanjiFact) -> some View {
        HStack(spacing: 8) {
            glyph(fact, size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(fact.entry.meanings.prefix(2).joined(separator: ", "))
                    .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                if !fact.kun.isEmpty { readings(fact.kun, lines: 1).font(.caption) }
                if !fact.entry.on.isEmpty { readings(fact.entry.on, lines: 1).font(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    #endif
}

extension KanjiFact {
    /// Shown in the widget gallery and as the placeholder before real data loads.
    static let sample = KanjiFact(
        entry: KanjiEntry(
            character: "食", strokes: [], grade: 2, on: ["ショク", "ジキ"], kun: ["く.う", "た.べる"],
            meanings: ["eat", "food"]
        ),
        verbs: [.sample], counters: []
    )
}

#if DEBUG
private let sampleEntry = KanjiWidgetEntry(date: .now, fact: .sample)

#Preview("Small", as: .systemSmall) {
    KanjiWidget()
} timeline: {
    sampleEntry
}

#Preview("Medium", as: .systemMedium) {
    KanjiWidget()
} timeline: {
    sampleEntry
}

#if os(iOS)
#Preview("Lock Screen", as: .accessoryRectangular) {
    KanjiWidget()
} timeline: {
    sampleEntry
}
#endif
#endif
