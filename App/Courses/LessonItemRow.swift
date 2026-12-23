import SwiftUI
import VerbKit

/// One item of a lesson with the data it points at, looked up once, so an open lesson doesn't change
/// when the data does.
struct LessonItem: Identifiable {
    enum Content {
        case verb(Verb)
        case word(Word)
        case grammar(GrammarPoint)
        case counter(Counter)
        case verbExample(VerbExample, Verb)
        /// `highlight` is the part of the sentence that shows the lesson's pattern.
        case grammarExample(GrammarExample, highlight: Range<Int>?)
        case counterExample(CounterExample, Counter)
    }

    let ref: ItemRef
    /// The item's place in teaching order, from 1. Kept while the lesson is filtered.
    let number: Int
    let content: Content

    var id: ItemRef { ref }

    /// `refs` with their data, in order; one that isn't in the data (or comes twice) is left out.
    static func resolve(
        _ refs: [ItemRef], verbs: [Verb], words: [Word], grammar: [GrammarPoint], counters: [Counter]
    ) -> [LessonItem] {
        var seen = Set<ItemRef>()
        var items: [LessonItem] = []
        for ref in refs where seen.insert(ref).inserted {
            guard let content = content(of: ref, verbs: verbs, words: words, grammar: grammar, counters: counters) else {
                continue
            }
            items.append(LessonItem(ref: ref, number: items.count + 1, content: content))
        }
        return items
    }

    private static func content(
        of ref: ItemRef, verbs: [Verb], words: [Word], grammar: [GrammarPoint], counters: [Counter]
    ) -> Content? {
        switch (ref.kind, ref.source) {
        case (.verb, _): verbs.first { $0.id == ref.id }.map(Content.verb)
        case (.word, _): words.first { $0.id == ref.id }.map(Content.word)
        case (.grammar, _): grammar.first { $0.id == ref.id }.map(Content.grammar)
        case (.counter, _): counters.first { $0.id == ref.id }.map(Content.counter)
        case (.example, .verbs?): verbExample(ref.id, in: verbs)
        case (.example, .grammar?): grammarExample(ref.id, in: grammar)
        case (.example, .counters?): counterExample(ref.id, in: counters)
        case (.example, nil): nil
        }
    }

    private static func verbExample(_ id: String, in verbs: [Verb]) -> Content? {
        for verb in verbs {
            if let example = verb.examples.first(where: { $0.id == id }) { return .verbExample(example, verb) }
        }
        return nil
    }

    /// Underlined as the grammar page does it: a usage's own particle first, a contrast's pattern first.
    private static func grammarExample(_ id: String, in grammar: [GrammarPoint]) -> Content? {
        for point in grammar {
            func found(_ examples: [GrammarExample], extra: [String] = [], particles: [String]) -> Content? {
                examples.first { $0.id == id }.map { example in
                    .grammarExample(example, highlight: GrammarHighlight.range(
                        of: example, patterns: extra + GrammarHighlight.patterns(of: point), particles: particles))
                }
            }
            for usage in point.usages {
                if let match = found(usage.examples, particles: point.particles(forUsage: usage.heading)) { return match }
            }
            for pitfall in point.pitfalls {
                if let match = found(pitfall.examples, particles: point.particles) { return match }
            }
            for contrast in point.contrasts {
                if let match = found(contrast.examples, extra: [contrast.pattern], particles: []) { return match }
            }
        }
        return nil
    }

    private static func counterExample(_ id: String, in counters: [Counter]) -> Content? {
        for counter in counters {
            let examples = counter.examples + counter.pitfalls.flatMap(\.examples)
            if let example = examples.first(where: { $0.id == id }) { return .counterExample(example, counter) }
        }
        return nil
    }
}

extension LessonItem {
    /// The item in plain text, for VoiceOver.
    var title: String {
        switch content {
        case let .verb(verb): verb.kanji ?? verb.dict
        case let .word(word): word.kanji ?? word.dict
        case let .grammar(point): point.title
        case let .counter(counter): counter.headwordUnits.map(\.text).joined()
        case let .verbExample(example, _): example.jp
        case let .grammarExample(example, _): example.jp
        case let .counterExample(example, _): example.jp
        }
    }

    /// What the item means, on one short line.
    var english: String {
        switch content {
        case let .verb(verb): verb.meaning
        case let .word(word): word.meaning
        case let .grammar(point): point.shortSummary
        case let .counter(counter): counter.shortMeaning
        case let .verbExample(example, _): example.en
        case let .grammarExample(example, _): example.en
        case let .counterExample(example, _): example.en
        }
    }
}

/// An item's Japanese alone, with its own readings, for a compact list of items.
struct LessonItemTitle: View {
    let item: LessonItem
    @Environment(\.furiganaDictionary) private var furigana

    var body: some View {
        switch item.content {
        case let .verb(verb): JapaneseText(units: verb.dictionaryUnits)
        case let .word(word): JapaneseText(units: word.headwordUnits)
        case let .grammar(point): JapaneseText(point.title).breaksOnlyAfter("・")
        case let .counter(counter): JapaneseText(units: counter.headwordUnits)
        case let .verbExample(example, _): JapaneseText(example.jp)
        case let .grammarExample(example, _): JapaneseText(example.jp)
        case let .counterExample(example, _):
            JapaneseText(example.jp)
                .environment(\.furiganaDictionary, furigana.map { example.furigana(over: $0) })
        }
    }
}

extension Word {
    /// The word as ruby units with its own reading, never the furigana dictionary's.
    var headwordUnits: [TextUnit] { kanji.map { TextUnit.ruby($0, reading: dict) } ?? [TextUnit(text: dict)] }
}

/// A numbered item of a lesson. A verb, grammar point or counter opens its own page, closing the
/// sheet My course is in; a word has no page and speaks on tap; an example can be read aloud.
struct LessonItemRow: View {
    let item: LessonItem

    @Environment(\.palette) private var palette
    @Environment(\.furiganaDictionary) private var furigana
    @Environment(\.openFromSheet) private var openFromSheet

    var body: some View {
        switch item.content {
        case let .verb(verb):
            link(.verb(verb.id)) { VerbRow(verb: verb) }
        case let .word(word):
            numbered {
                headword(word.headwordUnits, level: word.jlpt, detail: "\(word.meaning) · \(word.wordClass.displayName)")
                    .contentShape(Rectangle())
                    .textActions(word.kanji ?? word.dict)
                    .speakOnTap(word.dict)
                SpeakButton(text: word.dict)
            }
        case let .grammar(point):
            link(.grammar(point.id)) { GrammarRow(point: point) }
        case let .counter(counter):
            link(.counter(counter.id)) {
                headword(counter.headwordUnits, level: counter.jlpt, detail: counter.meaning)
            }
        case let .verbExample(example, verb):
            numbered { VerbExampleRow(example: example, verb: verb).speakOnTap(example.jp) }
        case let .grammarExample(example, highlight):
            numbered { ExampleRow(example: example, highlight: highlight) }
        case let .counterExample(example, counter):
            numbered { CounterExampleRow(example: example, dictionary: furigana, counter: counter) }
        }
    }

    private func numbered(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(item.number)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(palette.muted)
                .frame(minWidth: 20, alignment: .leading)
            content()
        }
        .multilineTextAlignment(.leading)
    }

    private func link(_ route: Route, @ViewBuilder _ content: () -> some View) -> some View {
        Button { openFromSheet(route) } label: {
            numbered {
                content().frame(maxWidth: .infinity, alignment: .leading)
                RowChevron()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func headword(_ units: [TextUnit], level: JLPTLevel?, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                JapaneseText(units: units)
                    .font(.headword(.title3))
                    .foregroundStyle(palette.ink)
                Spacer(minLength: 4)
                LevelBadge(level: level)
            }
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(palette.muted)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
