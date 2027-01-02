import XCTest
@testable import VerbKit

final class FeedbackSenderTests: XCTestCase {
    private func body(email: String?) throws -> [String: String] {
        let report = FeedbackReport(
            kind: .wrongData, message: "  いきました ", email: email, item: "Verb: いく (行く)", versions: "app 1.0 (1)", device: "iOS 26.1"
        )
        let id = try XCTUnwrap(UUID(uuidString: "0B6F2C1E-8A53-4C7E-9A55-1F2E3D4C5B6A"))
        let request = try FeedbackSender.request(report, id: id, endpoint: FeedbackSender.endpoint)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        return try JSONDecoder().decode([String: String].self, from: XCTUnwrap(request.httpBody))
    }

    /// The field names are the endpoint's (feedback/README.md).
    func testTheBodyIsTheTidiedReportWithItsId() throws {
        XCTAssertEqual(try body(email: " me@example.com "), [
            "id": "0B6F2C1E-8A53-4C7E-9A55-1F2E3D4C5B6A",
            "kind": "wrong-data",
            "message": "いきました",
            "email": "me@example.com",
            "item": "Verb: いく (行く)",
            "versions": "app 1.0 (1)",
            "device": "iOS 26.1",
        ])
        XCTAssertNil(try body(email: "")["email"])
    }

    func testOnlyAcceptedCountsAsSent() {
        XCTAssertNoThrow(try FeedbackSender.check(status: 202))
        XCTAssertThrowsError(try FeedbackSender.check(status: 429)) { XCTAssertEqual($0 as? FeedbackSendError, .tooMany) }
        for status in [0, 200, 302, 400, 503] {
            XCTAssertThrowsError(try FeedbackSender.check(status: status)) { XCTAssertEqual($0 as? FeedbackSendError, .failed) }
        }
    }
}
