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
        let fixture = AskUITestFixture(phase: "chat")
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: AskFixtureHTTPTransport(fixture: fixture))
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh(); store.draft = "Create"; await store.send(); await store.refresh()
        let original = try XCTUnwrap(store.proposals.first)
        await store.decide(original, decision: "approve", sourceChannelID: "source")
        let receipt = try await api.decide(conversationID: "ui-ask-conversation", proposalID: original.id, decision: "approve", requestID: "reused-key", expectedVersion: 1)
        XCTAssertEqual(receipt.proposal.version, 2)
        XCTAssertFalse(receipt.proposal.businessSucceeded)
        XCTAssertEqual(store.proposals.first?.version, 3)
        XCTAssertTrue(store.proposals.first?.businessSucceeded == true)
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
