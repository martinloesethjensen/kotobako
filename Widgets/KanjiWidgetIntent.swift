import AppIntents
import WidgetKit

enum KanjiWidgetSource: String, AppEnum {
    case mine, app

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Kanji"
    static let caseDisplayRepresentations: [KanjiWidgetSource: DisplayRepresentation] = [
        .mine: "My kanji",
        .app: "All kanji in Kotobako",
    ]
}

enum KanjiWidgetPace: String, AppEnum {
    case daily, threeHours

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "New kanji"
    static let caseDisplayRepresentations: [KanjiWidgetPace: DisplayRepresentation] = [
        .daily: "Every day",
        .threeHours: "Every 3 hours",
    ]

    var slotsPerDay: Int {
        switch self {
        case .daily: 1
        case .threeHours: 8
        }
    }
}

struct KanjiWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Kanji"
    static let description = IntentDescription(
        "Choose which kanji the widget goes through. My kanji are your favourites and the ones you practise."
    )

    /// Without any kanji of their own, the learner sees the app's.
    @Parameter(title: "Kanji", default: .mine)
    var source: KanjiWidgetSource

    @Parameter(title: "New kanji", default: .daily)
    var pace: KanjiWidgetPace
}
