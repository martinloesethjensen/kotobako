import SwiftUI
import WidgetKit

@main
struct KotobakoWidgets: WidgetBundle {
    var body: some Widget {
        VerbTableWidget()
        GrammarRuleWidget()
        CounterOfTheDayWidget()
        KanjiWidget()
    }
}
