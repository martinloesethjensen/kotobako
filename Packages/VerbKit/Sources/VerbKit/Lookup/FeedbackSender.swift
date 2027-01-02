import Foundation

public enum FeedbackSendError: Error, Equatable {
    /// The endpoint is taking no more reports for now.
    case tooMany
    /// No answer, or one that doesn't say the report was saved.
    case failed
}

/// Sends a report to the feedback endpoint (`feedback/` in this repository), which files it as a
/// public GitHub issue and keeps the email private.
public struct FeedbackSender: Sendable {
    public static let endpoint = URL(string: "https://feedback.kotobako.app/v1/reports")!

    private let endpoint: URL
    private let session: URLSession

    public init(endpoint: URL = FeedbackSender.endpoint, session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    /// Returns once the report is saved. Use the same `id` when trying the same report again, so it is
    /// filed once even if the first answer got lost. An edited report needs a new one.
    public func send(_ report: FeedbackReport, id: UUID) async throws {
        let response: URLResponse
        do {
            let request = try Self.request(report, id: id, endpoint: endpoint)
            (_, response) = try await session.data(for: request)
        } catch {
            throw FeedbackSendError.failed
        }
        try Self.check(status: (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    static func request(_ report: FeedbackReport, id: UUID, endpoint: URL) throws -> URLRequest {
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(Body(id: id, report: report.normalized()))
        return request
    }

    static func check(status: Int) throws {
        switch status {
        case 202: return
        case 429: throw FeedbackSendError.tooMany
        default: throw FeedbackSendError.failed
        }
    }

    /// The report's own fields with the id beside them.
    private struct Body: Encodable {
        let id: UUID
        let report: FeedbackReport

        private enum CodingKeys: String, CodingKey { case id }

        func encode(to encoder: Encoder) throws {
            try report.encode(to: encoder)
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(id, forKey: .id)
        }
    }
}
