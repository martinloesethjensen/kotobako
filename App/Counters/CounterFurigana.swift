import SwiftUI
import VerbKit

extension View {
    /// Layers these counters' own readings over the furigana dictionary, for text that mentions
    /// their counted forms and things: the dictionary alone reads 何本 as なに + ほん.
    func countingFurigana(_ counters: [Counter], bare: [Counter] = []) -> some View {
        modifier(CountingFurigana(counters: counters, bare: bare))
    }
}

private struct CountingFurigana: ViewModifier {
    let counters: [Counter]
    let bare: [Counter]
    @Environment(\.furiganaDictionary) private var dictionary

    func body(content: Content) -> some View {
        content.environment(\.furiganaDictionary, dictionary?.merging(Counter.furiganaReadings(counters, bare: bare)))
    }
}
