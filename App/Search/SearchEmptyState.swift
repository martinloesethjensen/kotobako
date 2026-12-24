import SwiftUI
import VerbKit

/// The scope chips, shown before typing and above results.
struct SearchScopeChips: View {
    @Binding var scope: SearchScope

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchScope.allCases, id: \.self) { option in
                    Button {
                        scope = option
                    } label: {
                        FilterChip(SearchDisplay.title(option), isOn: scope == option)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(scope == option ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
    }
}

/// Before typing: the title, the scope chips, the ways to the kanji list and practice, recent searches and how a query can be typed.
struct SearchEmptyState: View {
    @Binding var scope: SearchScope
    let recents: [String]
    let onPick: (String) -> Void
    let onBrowseKanji: () -> Void
    let onPractiseKanji: () -> Void
    let onClear: () -> Void

    @Environment(KanjiStore.self) private var kanjiStore: KanjiStore?
    @Environment(FuriganaStore.self) private var furigana
    @Environment(ReviewStore.self) private var reviews
    @AppStorage(FavouriteKanji.defaultsKey, store: .appGroup) private var favouritesRaw = ""
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("Search")
                        .font(.largeTitle.bold())
                        .foregroundStyle(palette.ink)
                    // furigana.json has no reading for 検索, so it is given here.
                    JapaneseText(units: [TextUnit(text: "検索", reading: "けんさく")])
                        .font(.headword(.title3))
                        .foregroundStyle(palette.muted)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .accessibilityAddTraits(.isHeader)

                SearchScopeChips(scope: $scope)

                kanjiSection
                if !recents.isEmpty { recentSection }
                anyWaySection
            }
            .padding(.vertical, 12)
        }
    }

    /// The way to the kanji list, with six kanji to show what it is: favourites first, then everyday ones.
    @ViewBuilder
    private var kanjiSection: some View {
        if let all = kanjiStore?.searchIndex?.entries, !all.isEmpty {
            let favourites = FavouriteKanji(rawValue: favouritesRaw).characters.sorted()
            let shown = Array(KanjiExtraction.kanji(in: [String(favourites), "食飲見出会行"]).prefix(6))
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Kanji")
                Button(action: onBrowseKanji) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Browse all kanji")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(palette.ink)
                                Text(SearchDisplay.kanjiLine(inApp: furigana.dictionary?.kanji.count ?? 0, all: all.count))
                                    .font(.subheadline)
                                    .foregroundStyle(palette.muted)
                            }
                            Spacer(minLength: 8)
                            RowChevron()
                        }
                        HStack(spacing: 6) {
                            ForEach(shown, id: \.self) { character in
                                Text(String(character))
                                    .font(.headword(.title2))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.5)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(palette.rule, lineWidth: 1))
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    .multilineTextAlignment(.leading)
                    .paperCard(cornerRadius: 14)
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                Button(action: onPractiseKanji) {
                    HStack(spacing: 12) {
                        Image(systemName: "pencil")
                            .foregroundStyle(palette.ink)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Practise kanji")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.ink)
                            Text(practiceLine(all))
                                .font(.subheadline)
                                .foregroundStyle(palette.muted)
                        }
                        Spacer(minLength: 8)
                        RowChevron()
                    }
                    .multilineTextAlignment(.leading)
                    .paperCard(cornerRadius: 14)
                    .contentShape(RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
        }
    }

    private func practiceLine(_ all: [KanjiEntry]) -> String {
        let summary = KanjiPracticeSummary(
            cards: reviews.cards(in: .kanji), entries: all, favourites: FavouriteKanji(rawValue: favouritesRaw), now: Date()
        )
        return SearchDisplay.practiceLine(summary)
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Recent") {
                Button("Clear", action: onClear)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            WrappingFlowLayout(spacing: 8) {
                ForEach(recents, id: \.self) { recent in
                    Button {
                        onPick(recent)
                    } label: {
                        Label {
                            JapaneseText(recent).foregroundStyle(palette.ink)
                        } icon: {
                            Image(systemName: "clock").foregroundStyle(palette.muted)
                        }
                        .font(.subheadline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(palette.card, in: Capsule())
                        .overlay(Capsule().stroke(palette.rule, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var anyWaySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Type it any way")
            VStack(spacing: 0) {
                row("Romaji") { Text("**nomu** → のむ") }
                Divider().overlay(palette.rule)
                row("Kana or kanji") { JapaneseText("飲む · のむ · ノム") }
                Divider().overlay(palette.rule)
                row("English") { Text("drink") }
                Divider().overlay(palette.rule)
                row("A kanji’s reading") { Text("ショク → 食") }
                Divider().overlay(palette.rule)
                row("A form") { JapaneseText("のんだ → 飲む") }
            }
            .paperCard(cornerRadius: 14)
        }
        .padding(.horizontal, 16)
    }

    private func row(_ label: String, @ViewBuilder value: () -> some View) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                Text(label).foregroundStyle(palette.muted)
                Spacer(minLength: 12)
                value().foregroundStyle(palette.ink)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(label).foregroundStyle(palette.muted)
                value().foregroundStyle(palette.ink)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}
