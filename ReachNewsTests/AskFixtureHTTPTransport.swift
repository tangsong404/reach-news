import Foundation
@testable import ReachNews

/// Preserve response MIME/security headers, unlike the JSON-only StubTransport helper.
struct AskFixtureHTTPTransport: HTTPTransporting {
    let fixture: AskUITestFixture
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try fixture.response(request)
    }
}
