import XCTest
import Foundation
@testable import ReachNews

final class AskRequestCancellationTests: XCTestCase {
    func testFoundationCancellationStaysCancellationOnBothAskTransports() async throws {
        let transport = StubTransport { _ in throw URLError(.cancelled) }
        let credentials = InMemoryCredentials(token: "synthetic-cancellation")
        let url = URL(string: "https://ui-fixture.invalid")!
        let agent = AskAgentAPIClient(baseURL: url, credentials: credentials, transport: transport)
        do { _ = try await agent.bootstrap(); XCTFail("Expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError, "A Foundation cancellation is not No network") }
        let conversation = AskAPIClient(baseURL: url, credentials: credentials, transport: transport)
        do { _ = try await conversation.snapshot(briefID: "b", conversationID: nil, cursors: AskCursors()); XCTFail("Expected cancellation") }
        catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertEqual(transport.recorded.count, 2, "Neither path automatically retries an unknown request")
    }

    func testGenuineLostConnectionIsStillARealTransportFailure() async throws {
        let transport = StubTransport { _ in throw URLError(.networkConnectionLost) }
        let credentials = InMemoryCredentials(token: "synthetic-network-failure")
        let url = URL(string: "https://ui-fixture.invalid")!
        do { _ = try await AskAgentAPIClient(baseURL: url, credentials: credentials, transport: transport).bootstrap(); XCTFail("Expected network failure") }
        catch { XCTAssertEqual(error as? AskClientError, .transport) }
        do { _ = try await AskAPIClient(baseURL: url, credentials: credentials, transport: transport).snapshot(briefID: "b", conversationID: nil, cursors: AskCursors()); XCTFail("Expected network failure") }
        catch { XCTAssertEqual(error as? AskClientError, .transport) }
    }
}
