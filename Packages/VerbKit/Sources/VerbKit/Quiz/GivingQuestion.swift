import Foundation

/// One giving and receiving question: a sentence from `GivingScene`, then who gave or who
/// received, with the scene's two people as the answers.
public struct GivingQuestion: Equatable, Sendable, Identifiable {
    public enum Asks: String, CaseIterable, Sendable {
        case gave, received
    }

    public var id: UUID
    public var scene: GivingScene
    public var asks: Asks
    /// The scene's person and the partner, shuffled.
    public var choices: [String]

    public init(id: UUID = UUID(), scene: GivingScene, asks: Asks, choices: [String]) {
        self.id = id
        self.scene = scene
        self.asks = asks
        self.choices = choices
    }

    public var sentence: String { scene.sentence ?? "" }
    public var answer: String { asks == .gave ? scene.giver : scene.receiver }
    public func isCorrect(_ choice: String) -> Bool { choice == answer }

    /// What quiz history records as the attempt's form id: "kureru.received", with ".omitted"
    /// when the sentence leaves the person out.
    public var formID: String { "\(scene.verb.rawValue).\(asks.rawValue)" + (scene.omitsPerson ? ".omitted" : "") }
}

/// Up to `count` different questions, shuffled: every verb with me, my family and an outsider,
/// asking both who gave and who received, plus くれる with 私 left out. "Me" is 私, ぼく or おれ.
/// くれる between two outsiders makes no question, as there is no such sentence.
public func buildGivingQuestions(kind: GivingScene.Kind, count: Int) -> [GivingQuestion] {
    var scenes: [GivingScene] = []
    for verb in GivingScene.Verb.allCases {
        for person in [GivingScene.Person.me, .family, .other] {
            scenes.append(GivingScene(kind: kind, verb: verb, person: person))
        }
    }
    scenes.append(GivingScene(kind: kind, verb: .kureru, person: .me, omitsPerson: true))

    let pool = scenes.filter(\.isPossible).flatMap { scene in
        GivingQuestion.Asks.allCases.map { asks in
            var scene = scene
            // Without the person in the sentence, the answer has to be plain 私.
            if scene.person == .me && !scene.omitsPerson {
                scene.person = [.me, .boku, .ore].randomElement() ?? .me
            }
            return GivingQuestion(scene: scene, asks: asks, choices: [scene.person.name, GivingScene.partner].shuffled())
        }
    }
    return Array(pool.shuffled().prefix(max(count, 0)))
}
