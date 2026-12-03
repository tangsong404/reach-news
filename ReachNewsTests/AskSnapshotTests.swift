import XCTest
@testable import ReachNews

@MainActor
final class AskSnapshotTests: XCTestCase {
    private func journal() -> AskPendingJournal {
        AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("ask-snapshot-\(UUID().uuidString)"))
    }

    func testIndependentPagesMergeMessagesBySequenceAndUpdateOldExecutionFromLaterEvents() async throws {
        let transport = SnapshotPages()
        let client = AskAPIClient(baseURL: URL(string: "https://snapshot.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let store = AskConversationStore(briefID: "b", api: client, stream: nil, journal: journal())
        await store.refresh()
        XCTAssertEqual(store.messages.count, 102)
        XCTAssertEqual(store.messages.first?.seq, 1)
        XCTAssertEqual(store.messages.last?.seq, 102)
        XCTAssertEqual(store.executions.first?.status, "running", "A later event must patch the execution read on page one")
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 2)
        let query = URLComponents(url: requests[1].url!, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(query.first { $0.name == "messageAfter" }?.value, "100")
        XCTAssertEqual(query.first { $0.name == "executionAfter" }?.value, "1")
        XCTAssertEqual(query.first { $0.name == "after" }?.value, "10")
    }

    func testNoIDAccessRevokedClearsAllPrivateEntities() async throws {
        let fixture = AskUITestFixture()
        let transport = StubTransport { request in let (d,r) = try fixture.response(request); return (r.statusCode,d) }
        let client = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        _ = try await client.enqueue(briefID: "ui-fixture-brief", text: "Private", requestID: "stable")
        let received = expectation(description: "revocation frame delivered")
        let stream = RevocationFrames { received.fulfill() }
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: client, stream: stream, journal: journal())
        await store.activate()
        await fulfillment(of: [received], timeout: 5)
        for _ in 0..<100 where !store.inaccessible { await Task.yield() }
        store.suspendObservation()
        XCTAssertTrue(store.inaccessible)
        XCTAssertTrue(store.messages.isEmpty)
        XCTAssertTrue(store.proposals.isEmpty)
        XCTAssertTrue(store.artifacts.isEmpty)
    }

    func testRejectIsNotApprovalAndDecisionsStayBoundToOneProposal() async throws {
        let fixture = AskUITestFixture()
        let transport = StubTransport { request in let (d,r) = try fixture.response(request); return (r.statusCode,d) }
        let client = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        _ = try await client.enqueue(briefID: "ui-fixture-brief", text: "Create", requestID: "stable")
        let rejected = try await client.decide(conversationID: "ui-ask-conversation", proposalID: "ui-proposal", decision: "reject", requestID: "reject-test", expectedVersion: 1)
        XCTAssertEqual(rejected.proposal.status, "rejected")
        XCTAssertFalse(rejected.proposal.businessSucceeded)
        XCTAssertEqual(rejected.decisionMessage?.decision, "reject")
        let repeated = try await client.decide(conversationID: "ui-ask-conversation", proposalID: "ui-proposal", decision: "approve", requestID: "approve-test", expectedVersion: 1)
        XCTAssertEqual(repeated.proposal.status, "rejected", "A decided proposal cannot silently change the accepted decision")
    }
}

private actor SnapshotPages: HTTPTransporting {
    private(set) var requests: [URLRequest] = []
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems ?? []
        let after = Int(query.first { $0.name == "messageAfter" }?.value ?? "0") ?? 0
        let first = after == 0
        let messages = (first ? Array(1...100) : [100, 101, 102]).map { seq -> [String: Any] in
            ["id": "m-\(seq)", "conversationId": "c", "executionId": NSNull(), "seq": seq,
             "role": "user", "text": "message \(seq)", "status": "completed", "createdAt": "2026-12-03T00:00:00Z"]
        }
        let execution: [String: Any] = ["id": "e", "conversationId": "c", "messageId": "m-1", "requestId": "r",
                                        "status": "queued", "createdAt": "2026-12-03T00:00:00Z", "updatedAt": "2026-12-03T00:00:00Z"]
        let event: [String: Any] = ["id": first ? 10 : 90, "conversationId": "c", "executionId": "e",
                                    "type": first ? "execution.queued" : "execution.running",
                                    "payload": first ? [:] : ["executionId": "e", "status": "running"], "createdAt": "2026-12-03T00:00:01Z"]
        let snapshot: [String: Any] = ["conversation": ["id": "c", "userId": "u", "briefId": "b"],
                                       "messages": messages, "executions": first ? [execution] : [], "events": [event],
                                       "activities": [], "proposals": [], "artifacts": [],
                                       "nextEventId": first ? 10 : 90, "nextMessageSeq": first ? 100 : 102,
                                       "nextExecutionCursor": 1, "nextActivityCursor": 0, "nextProposalCursor": 0, "nextArtifactCursor": 0,
                                       "hasMore": ["messages": first, "events": false, "executions": false, "activities": false, "proposals": false, "artifacts": false]]
        return (try JSONSerialization.data(withJSONObject: snapshot), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!)
    }
}

private struct RevocationFrames: AskEventStreaming {
    let signal: @Sendable () -> Void
    func frames(for request: URLRequest) -> AsyncThrowingStream<AskStreamFrame, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(AskStreamFrame(id: nil, event: "access.revoked", data: Data("{\"code\":\"not_found\"}".utf8)))
            signal()
            continuation.finish()
        }
    }
}
