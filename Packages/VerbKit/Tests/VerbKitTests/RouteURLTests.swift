import XCTest
@testable import VerbKit

final class RouteURLTests: XCTestCase {
    func testVerbRoundTrip() {
        let route = Route.verb("たべる")
        XCTAssertEqual(Route(url: route.url), route)
        XCTAssertEqual(route.url.scheme, "kotobako")
        XCTAssertEqual(route.url.host, "verb")
    }

    func testGrammarRoundTrip() {
        let route = Route.grammar("n-desu")
        XCTAssertEqual(Route(url: route.url), route)
    }

    /// The pitfall anchor is in-app only: the link is the plain lesson link and opens at the top.
    func testGrammarPitfallAnchorIsLeftOutOfTheURL() {
        let anchored = Route.grammar("n-desu", pitfall: 2)
        XCTAssertEqual(anchored.url, Route.grammar("n-desu").url)
        XCTAssertEqual(anchored.url.absoluteString, "kotobako://grammar/n-desu")
        XCTAssertEqual(Route(url: anchored.url), .grammar("n-desu"))
    }

    func testCounterAndGroupRoundTripIncludingHyphenatedIDs() {
        for route in [Route.counter("hon"), .counter("kai-floor"), .counterGroup("drinks"), .counterGroup("times-floors")] {
            XCTAssertEqual(Route(url: route.url), route)
        }
        XCTAssertEqual(Route.counter("kai-floor").url.absoluteString, "kotobako://counter/kai-floor")
        XCTAssertEqual(Route.counterGroup("times-floors").url.absoluteString, "kotobako://counters/times-floors")
    }

    func testCounterLinksNeedAnID() throws {
        for text in ["kotobako://counter", "kotobako://counter/", "kotobako://counters/"] {
            XCTAssertNil(Route(url: try XCTUnwrap(URL(string: text))), text)
        }
    }

    func testIdWithSpaceAndSlashRoundTrips() {
        for id in ["to eat", "a/b", "100%"] {
            XCTAssertEqual(Route(url: Route.verb(id).url), .verb(id))
        }
    }

    func testParsesPercentEncodedLink() throws {
        let url = try XCTUnwrap(URL(string: "kotobako://verb/%E3%81%9F%E3%81%B9%E3%82%8B"))
        XCTAssertEqual(Route(url: url), .verb("たべる"))
    }

    func testRejectsOtherLinks() throws {
        for text in ["https://verb/たべる", "kotobako://other/x", "kotobako://verb", "kotobako://verb/", "kotobako:///x"] {
            let url = try XCTUnwrap(URL(string: text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? text))
            XCTAssertNil(Route(url: url), text)
        }
    }

    func testSchemeAndHostAreCaseInsensitive() throws {
        let url = try XCTUnwrap(URL(string: "KOTOBAKO://VERB/x"))
        XCTAssertEqual(Route(url: url), .verb("x"))
    }

    func testRejectsGrammarWithoutId() throws {
        for text in ["kotobako://grammar", "kotobako://grammar/"] {
            XCTAssertNil(Route(url: try XCTUnwrap(URL(string: text))), text)
        }
    }

    func testCourseRouteRoundTrip() {
        let route = Route.course("c7k2mq")
        XCTAssertEqual(route.url.absoluteString, "kotobako://course/c7k2mq")
        XCTAssertEqual(Route(url: route.url), route)
    }

    /// The course's sheet explains an unknown or withdrawn id itself, so the link always opens.
    func testCourseRouteResolvesEvenWhenUnknown() {
        XCTAssertEqual(Route.course("gone00").resolve(verbs: [], grammarPoints: []), .course("gone00"))
    }

    func testRejectsCourseWithoutId() throws {
        for text in ["kotobako://course", "kotobako://course/"] {
            XCTAssertNil(Route(url: try XCTUnwrap(URL(string: text))), text)
        }
    }
}
