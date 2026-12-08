import XCTest
@testable import ReachNews

@MainActor
final class AskV3ConversationEventSafetyTests: XCTestCase {
    private func journal() -> AskPendingJournal {
        AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("v3-event-safety-\(UUID().uuidString)"))
    }
    func testV3MalformedConversationMessagesNeverReachReducerOrCursor() async throws {
        let fixture = AskAgentUITestFixture()
        let transport = StubTransport { request in
            let (data, response) = try fixture.response(request)
            return (response.statusCode, data)
        }
        let credentials = InMemoryCredentials(token: "synthetic-event-only")
        let url = URL(string: "https://ui-fixture.invalid")!
        let bootstrap = try await AskAgentAPIClient(baseURL: url, credentials: credentials, transport: transport).bootstrap()
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: AskAPIClient(baseURL: url, credentials: credentials, transport: transport), stream: nil,
                                         journal: journal(), isAgentContext: true, boundConversationID: bootstrap.agent.activeConversationId)
        await store.refresh()
        let conversation = try XCTUnwrap(store.conversation)
        let before = store.lastEventID
        let message: [String: Any] = ["id": "new-message", "conversationId": conversation.id, "executionId": NSNull(), "seq": 50,
                                      "role": "assistant", "text": "Must not reach the reducer", "status": "completed", "createdAt": "2026-12-04T00:00:00.000Z",
                                      "kind": "text", "proposalId": NSNull(), "decision": NSNull(), "segmentSeq": 1, "isFinal": 1]
        for mutation in ["missing-segment", "boolean-final", "unknown-type", "private-envelope"] {
            var changed = message
            if mutation == "missing-segment" { changed.removeValue(forKey: "segmentSeq") }
            if mutation == "boolean-final" { changed["isFinal"] = true }
            var event: [String: Any] = ["id": before + 10, "conversationId": conversation.id, "executionId": NSNull(),
                                        "type": "message.created", "createdAt": "2026-12-04T00:00:00.000Z", "payload": ["message": changed]]
            if mutation == "unknown-type" { event["type"] = "model.private_state" }
            if mutation == "private-envelope" { event["checkpoint"] = "not-public" }
            let frame = AskStreamFrame(id: String(before + 10), event: "message.created", data: try JSONSerialization.data(withJSONObject: event))
            do { try await store.consumeConversationFrame(frame); XCTFail("Malformed \(mutation) must be rejected") }
            catch { XCTAssertEqual(error as? AskClientError, .protocolMismatch) }
            XCTAssertEqual(store.lastEventID, before)
            XCTAssertFalse(store.messages.contains { $0.id == "new-message" })
        }
        store.suspendObservation()
    }

    func testExplicitLegacyBriefContextIsReadOnlyButCanStillBeCancelled() async throws {
        let fixture = AskUITestFixture(phase: "chat")
        let transport = StubTransport { request in
            let (data, response) = try fixture.response(request)
            guard request.httpMethod == "GET", request.url?.path.hasSuffix("/receipt") != true else { return (response.statusCode, data) }
            var value = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            if var conversation = value["conversation"] as? [String: Any] {
                conversation["kind"] = "brief"; value["conversation"] = conversation
            }
            return (response.statusCode, try JSONSerialization.data(withJSONObject: value))
        }
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "synthetic-legacy"), transport: transport)
        _ = try await api.enqueue(briefID: "ui-fixture-brief", text: "Historical question", requestID: "legacy-key")
        let outbox = journal()
        let pending = AskPendingMessage(id: "old-unsent-key", text: "Restored old pending message")
        let decision = AskPendingDecision(conversationId: "ui-ask-conversation", proposalId: "ui-proposal", executionId: "ui-execution-1", decision: "approve", requestId: "old-decision-key", expectedVersion: 1)
        try outbox.save(AskPendingJournal.Entry(pending: [pending], initialText: "Old initial question", initialID: "old-initial-key", decisions: [decision], receiptHandles: [decision]), identity: XCTUnwrap(api.identity), briefID: "ui-fixture-brief")
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: outbox)
        defer { store.suspendObservation() }
        await store.activate()
        store.suspendObservation()
        await store.retry(pending)
        await store.retryDecision(decision)
        XCTAssertEqual(store.conversation?.kind, "brief")
        XCTAssertTrue(transport.recorded.contains { $0.method == "GET" && $0.url.path.hasSuffix("/receipt") }, "An old decision may only reconcile its safe receipt")
        let proposal = try XCTUnwrap(store.proposals.first)
        XCTAssertTrue(proposal.actionable())
        XCTAssertFalse(store.canDecide(proposal), "Historical pending grants must not become new v3 authorization")
        await store.decide(proposal, decision: "approve", sourceChannelID: "source")
        store.draft = "Do not enqueue into history"
        XCTAssertFalse(store.canSend)
        await store.send()
        XCTAssertFalse(transport.recorded.contains { $0.url.path.hasSuffix("/decision") })
        XCTAssertEqual(transport.recorded.filter { $0.method == "POST" && $0.url.path.hasSuffix("/ask") }.count, 1)
        await store.cancel(try XCTUnwrap(store.activeExecutions.first))
        XCTAssertEqual(store.executions.first?.status, "cancelled", "Explicit legacy cancellation remains allowed")
    }
}
