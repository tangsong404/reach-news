import XCTest
@testable import ReachNews

@MainActor
final class AskApprovalV2RecoveryTests: XCTestCase {
    private func journal() -> AskPendingJournal {
        AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("v2-recovery-\(UUID().uuidString)"))
    }
    func testWaitingDecisionRestoresOriginalExecutionAndKeepsLocatorAfterAcceptance() async throws {
        let fixture = AskUITestFixture(phase: "chat")
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: AskFixtureHTTPTransport(fixture: fixture))
        let outbox = journal()
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: outbox)
        await store.refresh()
        store.draft = "Create"
        await store.send()
        await store.refresh()
        XCTAssertTrue(store.supportsApprovalV2)
        XCTAssertEqual(store.activeExecutions.first?.status, "waiting_approval")
        XCTAssertNil(store.running)
        let proposal = try XCTUnwrap(store.proposals.first)
        XCTAssertTrue(store.canDecide(proposal))
        await store.decide(proposal, decision: "approve", sourceChannelID: "source")
        XCTAssertEqual(store.executions.count, 1)
        XCTAssertEqual(store.executions.first?.status, "completed")
        XCTAssertTrue(store.proposals.first?.businessSucceeded == true)
        XCTAssertEqual(store.messages.filter { $0.kind == "approval_decision" }.count, 1)
        XCTAssertEqual(store.messages.last?.role, "assistant")
        let entry = outbox.load(identity: try XCTUnwrap(api.identity), briefID: "ui-fixture-brief")
        XCTAssertEqual(entry.receiptHandles?.first?.proposalId, proposal.id)
        XCTAssertTrue(entry.decisions?.isEmpty == true)
    }
    func testFrozenReceiptDoesNotRegressLatestSuccess() async throws {
        let held = expectation(description: "Accepted decision response is delayed")
        let transport = HeldV2DecisionTransport(fixture: AskUITestFixture(phase: "chat"), signal: { held.fulfill() })
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh(); store.draft = "Create"; await store.send(); await store.refresh()
        let original = try XCTUnwrap(store.proposals.first)
        let decision = Task { await store.decide(original, decision: "approve", sourceChannelID: "source") }
        await fulfillment(of: [held], timeout: 5)
        await store.refresh() // A newer v3 snapshot arrives before the frozen v2 receipt.
        XCTAssertEqual(store.proposals.first?.version, 3)
        XCTAssertEqual(store.executions.first?.status, "completed")
        await transport.release()
        await decision.value
        XCTAssertEqual(store.proposals.first?.version, 3)
        XCTAssertTrue(store.proposals.first?.businessSucceeded == true)
        XCTAssertEqual(store.executions.first?.status, "completed")
        XCTAssertEqual(store.messages.filter { $0.kind == "approval_decision" }.count, 1)
        XCTAssertFalse(store.canDecide(original))
    }
    func testV1PrivateConversationNeverEnablesNewApproval() async throws {
        let fixture = AskUITestFixture(phase: "chat")
        let transport = StubTransport { request in
            let (data, response) = try fixture.response(request)
            if request.httpMethod == "GET" {
                var value = try JSONSerialization.jsonObject(with: data) as! [String: Any]
                value.removeValue(forKey: "protocolVersion"); value.removeValue(forKey: "capabilities")
                return (response.statusCode, try JSONSerialization.data(withJSONObject: value))
            }
            return (response.statusCode, data)
        }
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh(); store.draft = "Create"; await store.send(); await store.refresh()
        XCTAssertNotNil(store.conversation)
        XCTAssertFalse(store.supportsApprovalV2)
        XCTAssertFalse(store.canDecide(try XCTUnwrap(store.proposals.first)))
        XCTAssertTrue(transport.recorded.filter { $0.url.path.hasSuffix("/decision") }.isEmpty)
    }
}

private actor HeldV2DecisionTransport: HTTPTransporting {
    let fixture: AskUITestFixture
    let signal: @Sendable () -> Void
    private var continuation: CheckedContinuation<Void, Never>?
    init(fixture: AskUITestFixture, signal: @escaping @Sendable () -> Void) { self.fixture = fixture; self.signal = signal }
    func release() { continuation?.resume(); continuation = nil }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let result = try fixture.response(request)
        if request.url!.path.hasSuffix("/decision") {
            await withCheckedContinuation { held in continuation = held; signal() }
        }
        return result
    }
}
