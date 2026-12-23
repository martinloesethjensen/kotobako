import SwiftUI
import VerbKit

extension View {
    /// A tab root's navigation title with the theme's motif beside the large title (iOS, where the
    /// screen has a large title). The bar still draws the screen's `navigationSubtitle` under it,
    /// and the inline title once the large title collapses. `showsMotif` false gives a plain title
    /// (a Word Bank folder below the root). Mac: title only.
    /// `units` give a Japanese title its own readings: the bar doesn't redraw it when the furigana
    /// dictionary arrives.
    func motifTitle(_ title: String, units: [TextUnit]? = nil, showsMotif: Bool = true) -> some View {
        modifier(MotifTitle(title: title, units: units, showsMotif: showsMotif))
    }
}

private struct MotifTitle: ViewModifier {
    let title: String
    let units: [TextUnit]?
    let showsMotif: Bool
    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        #if os(iOS)
        if showsMotif {
            content
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .largeTitle) {
                        // The motif follows the title rather than sitting at the far edge, where the
                        // toolbar's buttons cover it once a subtitle lifts the large title.
                        HStack(alignment: .lastTextBaseline, spacing: 10) {
                            // 早見表 is Japanese: furigana when it is on.
                            JapaneseText(units: units ?? [TextUnit(text: title)])
                                .font(.largeTitle.bold())
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                            // At accessibility sizes the title needs the whole width.
                            if !typeSize.isAccessibilitySize { TitleMotifView() }
                            Spacer(minLength: 0)
                        }
                        // One heading, read as the title: not ruby fragments, not the motif.
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(title)
                        .accessibilityAddTraits(.isHeader)
                    }
                }
        } else {
            content.navigationTitle(title)
        }
        #else
        content.navigationTitle(title)
        #endif
    }
}
