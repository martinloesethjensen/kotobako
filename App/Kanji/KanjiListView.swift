import SwiftUI
import VerbKit

/// How the kanji list draws a kanji; kept in the app's defaults.
enum KanjiListLayout: String, CaseIterable {
    static let defaultsKey = "kanjiList.layout"

    case tiles, rows

    var title: String {
        switch self {
        case .tiles: "Tiles"
        case .rows: "Rows"
        }
    }
}

/// Every kanji by school grade, as tiles or rows, starting with those the app uses. Opened from the Search
/// tab; a kanji opens its page.
struct KanjiListView: View {
    let open: (Character) -> Void
    let onPractise: () -> Void

    @Environment(KanjiStore.self) private var store: KanjiStore?
    @Environment(FuriganaStore.self) private var furigana
    @Environment(ReviewStore.self) private var reviews
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(FavouriteKanji.defaultsKey, store: .appGroup) private var favouritesRaw = ""
    @AppStorage(KanjiListLayout.defaultsKey) private var layout = KanjiListLayout.tiles
    @State private var filter = KanjiListFilter()

    private var favourites: FavouriteKanji { FavouriteKanji(rawValue: favouritesRaw) }

    var body: some View {
        let favourites = favourites
        let entries = store?.searchIndex?.entries ?? []
        let sections = filter.sections(
            of: entries, appKanji: furigana.dictionary?.kanji ?? [], favourites: favourites,
            practising: Set(reviews.cards(in: .kanji).compactMap(\.id.subject.first))
        )
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                // With nothing to count, the empty state says it.
                if !sections.isEmpty {
                    Text(KanjiDisplay.listSummary(sections.reduce(0) { $0 + $1.entries.count }, filter: filter))
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .padding(.horizontal, 16)
                }
                chips
                if sections.isEmpty {
                    if entries.isEmpty {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                    } else {
                        emptyState
                    }
                }
                ForEach(sections) { section in
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(KanjiDisplay.gradeTitle(section.grade)) {
                            Text(KanjiDisplay.count(section.entries.count))
                                .font(.subheadline)
                                .foregroundStyle(palette.muted)
                        }
                        switch layout {
                        case .tiles: tiles(section.entries, favourites: favourites)
                        case .rows: rows(section.entries, favourites: favourites)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
            .padding(.vertical, 12)
        }
        .paperBackground()
        .navigationTitle("Kanji")
        #if os(iOS)
        // Search's own bar is inline, and a pushed page would inherit that.
        .navigationBarTitleDisplayMode(.large)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Picker("Layout", selection: $layout) {
                    ForEach(KanjiListLayout.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            // The switch has its own outline, so it doesn't share a glass capsule with the button.
            .sharedBackgroundVisibility(.hidden)
            ToolbarItem(placement: .primaryAction) {
                Button("Practise", systemImage: "pencil", action: onPractise)
            }
        }
    }

    // MARK: Filters

    private var chips: some View {
        ScrollViewReader { scroller in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        Picker("Kanji", selection: $filter.appOnly) {
                            Text(KanjiDisplay.scopeTitle(appOnly: true)).tag(true)
                            Text(KanjiDisplay.scopeTitle(appOnly: false)).tag(false)
                        }
                    } label: {
                        FilterChip(KanjiDisplay.scopeTitle(appOnly: filter.appOnly),
                                   isOn: filter.appOnly && filter.usesAppOnly, showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    // Favourites and practised kanji show whether or not the app uses them.
                    .disabled(!filter.usesAppOnly)
                    .opacity(filter.usesAppOnly ? 1 : 0.45)

                    Menu {
                        Picker("Grade", selection: $filter.grade) {
                            Text("All grades").tag(Int?.none)
                            ForEach([1, 2, 3, 4, 5, 6, 8], id: \.self) { grade in
                                Text(KanjiDisplay.gradeTitle(grade)).tag(Int?.some(grade))
                            }
                        }
                    } label: {
                        FilterChip(filter.grade.map(KanjiDisplay.gradeTitle) ?? "Grade", isOn: filter.grade != nil,
                                   showsChevron: true)
                    }
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)

                    Button {
                        filter.favouritesOnly.toggle()
                    } label: {
                        FilterChip("Favourites", isOn: filter.favouritesOnly)
                    }
                    .buttonStyle(.plain)

                    Button {
                        filter.practisingOnly.toggle()
                        withAnimation { scroller.scrollTo("practising") }
                    } label: {
                        FilterChip("Practising", isOn: filter.practisingOnly)
                    }
                    .buttonStyle(.plain)
                    .id("practising")
                }
                .padding(.horizontal, 16)
            }
            .scrollClipDisabled()
        }
    }

    private var emptyState: some View {
        Group {
            if filter.favouritesOnly && favourites.isEmpty {
                PaperEmptyState("No favourite kanji yet", message: "Tap the star on a kanji to keep it here.",
                                glyph: "星")
            } else if filter.practisingOnly && reviews.cards(in: .kanji).isEmpty {
                PaperEmptyState("No kanji in practice yet", message: "Open a kanji and tap Practise this kanji.",
                                glyph: "練")
            } else {
                PaperEmptyState("No kanji here", message: "Try another grade, or show all kanji.", glyph: "無")
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Kanji

    private func tiles(_ entries: [KanjiEntry], favourites: FavouriteKanji) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 130 : 76), spacing: 8)], spacing: 8
        ) {
            ForEach(entries, id: \.character) { entry in
                let isFavourite = favourites.contains(entry.character)
                Button { open(entry.character) } label: { KanjiTile(entry: entry, isFavourite: isFavourite) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(isFavourite ? "Remove from favourites" : "Add to favourites",
                               systemImage: isFavourite ? "star.slash" : "star") { toggle(entry.character) }
                    }
            }
        }
    }

    private func rows(_ entries: [KanjiEntry], favourites: FavouriteKanji) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(entries, id: \.character) { entry in
                let isFavourite = favourites.contains(entry.character)
                if entry != entries.first { Divider().overlay(palette.rule) }
                HStack(spacing: 4) {
                    Button { open(entry.character) } label: {
                        HStack(spacing: 12) {
                            KanjiRowLabel(entry: entry)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button { toggle(entry.character) } label: {
                        Image(systemName: isFavourite ? "star.fill" : "star")
                            .foregroundStyle(isFavourite ? AnyShapeStyle(.yellow) : AnyShapeStyle(palette.muted))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        "\(isFavourite ? "Remove" : "Add") \(String(entry.character)) \(isFavourite ? "from" : "to") favourites"
                    )
                }
            }
        }
        .paperCard(cornerRadius: 14)
    }

    private func toggle(_ character: Character) {
        var updated = favourites
        updated.toggle(character)
        favouritesRaw = updated.rawValue
    }
}
