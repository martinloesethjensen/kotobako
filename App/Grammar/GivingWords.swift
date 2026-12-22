import VerbKit

/// The English for a `GivingScene`, shared by the diagram and the quiz.
extension GivingScene {
    var english: String {
        let subject = switch person {
        case .me, .boku, .ore: "I"
        case .family: "My little sister"
        case .other: "Maria"
        }
        let object = person.isMe ? "me" : "my little sister"
        return switch (kind, verb) {
        case (.gift, .ageru): "\(subject) gave Tanaka flowers."
        case (.gift, .kureru): "Tanaka gave \(object) flowers."
        case (.gift, .morau): "\(subject) got flowers from Tanaka."
        case (.favour, .ageru): "\(subject) taught Tanaka Japanese."
        case (.favour, .kureru): "Tanaka taught \(object) Japanese."
        case (.favour, .morau): "\(subject) got Tanaka to teach \(person.isMe ? "me" : "her") Japanese."
        }
    }
}
