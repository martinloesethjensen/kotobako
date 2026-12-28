/// The kanji of one school grade in the kanji list.
public struct KanjiListSection: Equatable, Sendable, Identifiable {
    /// 1–6, or 8 for the jōyō kanji taught in secondary school; nil for the rest.
    public let grade: Int?
    public let entries: [KanjiEntry]

    public var id: Int { grade ?? 0 }
}

/// Which kanji the kanji list shows.
public struct KanjiListFilter: Equatable, Sendable {
    /// Only the kanji the app's own words and sentences use.
    public var appOnly: Bool
    /// One school grade; nil for all of them.
    public var grade: Int?
    /// Only starred kanji. These show whether or not the app uses them: `appOnly` is ignored.
    public var favouritesOnly: Bool
    /// Only kanji the learner reviews. Like favourites, whether or not the app uses them.
    public var practisingOnly: Bool

    /// Whether `appOnly` counts: a kanji the learner chose shows either way.
    public var usesAppOnly: Bool { !favouritesOnly && !practisingOnly }

    public init(appOnly: Bool = true, grade: Int? = nil, favouritesOnly: Bool = false, practisingOnly: Bool = false) {
        self.appOnly = appOnly
        self.grade = grade
        self.favouritesOnly = favouritesOnly
        self.practisingOnly = practisingOnly
    }

    /// The matching kanji by grade, in the order of `entries` (which come in school order); within a grade,
    /// fewest strokes first, so the simple ones (一, 二) lead.
    public func sections(
        of entries: [KanjiEntry], appKanji: Set<Character>, favourites: FavouriteKanji,
        practising: Set<Character> = []
    ) -> [KanjiListSection] {
        var order: [Int?] = []
        var byGrade: [Int?: [KanjiEntry]] = [:]
        for entry in entries
            where matches(entry, appKanji: appKanji, favourites: favourites, practising: practising) {
            if byGrade[entry.grade] == nil { order.append(entry.grade) }
            byGrade[entry.grade, default: []].append(entry)
        }
        return order.map { grade in
            let numbered = (byGrade[grade] ?? []).enumerated().sorted {
                ($0.element.strokes.count, $0.offset) < ($1.element.strokes.count, $1.offset)
            }
            return KanjiListSection(grade: grade, entries: numbered.map(\.element))
        }
    }

    private func matches(
        _ entry: KanjiEntry, appKanji: Set<Character>, favourites: FavouriteKanji, practising: Set<Character>
    ) -> Bool {
        if let grade, entry.grade != grade { return false }
        if favouritesOnly, !favourites.contains(entry.character) { return false }
        if practisingOnly, !practising.contains(entry.character) { return false }
        return !usesAppOnly || !appOnly || appKanji.contains(entry.character)
    }
}

/// The pages in the app about words written with a kanji.
public struct KanjiUses: Equatable, Sendable {
    /// A counted word and a counter whose page lists it.
    public struct Thing: Equatable, Sendable, Identifiable {
        public let thing: CountedThing
        public let counterID: String
        public var id: String { thing.word }
    }

    public let verbs: [Verb]
    public let counters: [Counter]
    public let things: [Thing]

    public var isEmpty: Bool { verbs.isEmpty && counters.isEmpty && things.isEmpty }

    public init(of character: Character, verbs: [Verb], counters: [Counter]) {
        self.verbs = verbs.filter { $0.kanji?.contains(character) == true }
        self.counters = counters.filter { $0.counter.contains(character) }
        var seen = Set<String>()
        things = counters.flatMap { counter in
            counter.thingsByFit.filter { $0.word.contains(character) }.map { Thing(thing: $0, counterID: counter.id) }
        }
        .filter { seen.insert($0.thing.word).inserted }
    }
}
