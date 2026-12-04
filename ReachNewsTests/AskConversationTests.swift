import XCTest
@testable import ReachNews

@MainActor
final class AskConversationTests: XCTestCase {
    private func journal() -> AskPendingJournal {
        AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("ask-test-\(UUID().uuidString)"))
    }
    func testSnapshotAndEnqueueUseIndependentCursorsAndStableRequestID() async throws {
        let fixture = AskUITestFixture()
        let transport = StubTransport { request in
            let (data, response) = try fixture.response(request)
            return (response.statusCode, data)
        }
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let snapshot = try await api.snapshot(briefID: "ui-fixture-brief", conversationID: nil, cursors: AskCursors())
        XCTAssertEqual(snapshot.conversation.userId, "ui-fixture-user")
        XCTAssertTrue(snapshot.messages.isEmpty)
        let accepted = try await api.enqueue(briefID: "ui-fixture-brief", text: "Question", requestID: "stable-key")
        XCTAssertEqual(accepted.execution.requestId, "stable-key")
        XCTAssertEqual(accepted.message.role, "user")
        let repeated = try await api.enqueue(briefID: "ui-fixture-brief", text: "Question", requestID: "stable-key")
        XCTAssertTrue(repeated.reused)
        XCTAssertEqual(repeated.message.id, accepted.message.id)
        let request = try XCTUnwrap(transport.recorded.first)
        let query = URLComponents(url: request.url, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(Set(query.map(\.name)), ["after", "messageAfter", "executionAfter", "activityAfter", "proposalAfter", "artifactAfter", "limit"])
    }

    func testRunningExecutionDoesNotLockComposerAndCancelHasRealState() async throws {
        let fixture = AskUITestFixture()
        let api = makeAPI(fixture)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh()
        store.draft = "First"
        await store.send()
        XCTAssertEqual(store.messages.filter { $0.role == "user" }.count, 1)
        XCTAssertEqual(store.running?.status, "running")
        store.draft = "Second"
        XCTAssertTrue(store.canSend)
        await store.send()
        XCTAssertEqual(store.messages.filter { $0.role == "user" }.count, 2)
        let running = try XCTUnwrap(store.running)
        await store.cancel(running)
        XCTAssertEqual(store.executions.first { $0.id == running.id }?.status, "cancelled")
    }

    /// The fixture's capabilities dict decodes into the attachments
    /// capability (the plus button's gate).
    func testAttachmentsCapabilityDecodesFromFixtureJSON() throws {
        let json = Data("""
        {"approvalContinuation":true,"askPromptEditable":true,"attachments":{"images":true,"maxCount":4,"maxBytes":5242880}}
        """.utf8)
        let capabilities = try JSONDecoder().decode(AskCapabilities.self, from: json)
        XCTAssertEqual(capabilities.attachments?.images, true)
        XCTAssertEqual(capabilities.attachments?.maxCount, 4)
        XCTAssertEqual(capabilities.attachments?.maxBytes, 5242880)
    }

    /// End to end through the real fixture, transport, client and store:
    /// after a refresh the store reports attachments enabled, so the
    /// composer's plus button renders.
    func testStoreReadsAttachmentsCapabilityFromFixtureSnapshot() async throws {
        let fixture = AskUITestFixture(attachments: true)
        let api = makeAPI(fixture)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh()
        XCTAssertTrue(store.attachmentsEnabled)
        XCTAssertEqual(store.remainingAttachmentSlots, 4)
    }

    func testOutboxInitialQuestionSurvivesStoreRecreationWithoutNewPost() async throws {
        let fixture = AskUITestFixture()
        let api = makeAPI(fixture)
        let outbox = journal()
        let first = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: outbox)
        await first.activate(initialQuestion: "Initial")
        first.suspendObservation()
        let original = try XCTUnwrap(first.executions.first?.requestId)
        let restored = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: outbox)
        await restored.activate(initialQuestion: "Initial")
        restored.suspendObservation()
        XCTAssertEqual(restored.executions.count, 1)
        XCTAssertEqual(restored.executions.first?.requestId, original)
        await restored.activate(initialQuestion: "Initial", requestID: "a-new-explicit-send")
        restored.suspendObservation()
        XCTAssertEqual(restored.executions.count, 2, "An explicit new send of identical text must not be silently swallowed")
    }

    func testIdentityChangeImmediatelyClearsPrivateContent() async {
        let fixture = AskUITestFixture()
        let credentials = InMemoryCredentials(token: "A")
        let transport = StubTransport { request in let (d,r) = try fixture.response(request); return (r.statusCode,d) }
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: credentials, transport: transport)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh()
        store.draft = "Private"
        await store.send()
        XCTAssertFalse(store.messages.isEmpty)
        try? credentials.store(token: "B")
        store.validateIdentity()
        XCTAssertTrue(store.inaccessible)
        XCTAssertTrue(store.messages.isEmpty)
        XCTAssertTrue(store.proposals.isEmpty)
        XCTAssertEqual(store.draft, "")
    }

    func testProposalSuccessUsesActualResultNotImaginaryOKField() async throws {
        let fixture = AskUITestFixture()
        let api = makeAPI(fixture)
        _ = try await api.enqueue(briefID: "ui-fixture-brief", text: "Create", requestID: "proposal-test")
        let receipt = try await api.decide(conversationID: "ui-ask-conversation", proposalID: "ui-proposal", decision: "approve", requestID: "decision-test", expectedVersion: 1)
        XCTAssertFalse(receipt.proposal.businessSucceeded, "202 records the decision; the worker has not applied it yet")
        let snapshot = try await api.snapshot(briefID: "ui-fixture-brief", conversationID: nil, cursors: AskCursors())
        XCTAssertTrue(snapshot.proposals.first?.businessSucceeded == true)
        XCTAssertEqual(snapshot.proposals.first?.v2Result?.result?.channelId, "ui-created")
        let file = try XCTUnwrap(snapshot.artifacts.first)
        let data = try await api.download(conversationID: "ui-ask-conversation", artifact: file)
        XCTAssertTrue(String(decoding: data, as: UTF8.self).hasPrefix("<html>"), "HTML is bytes for plain Text, never a web preview")
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh()
        await store.preview(file)
        let firstExport = try XCTUnwrap(store.fileForExport())
        let secondExport = try XCTUnwrap(store.fileForExport())
        XCTAssertEqual(firstExport, secondExport, "Repeated share must not leak older private temporary copies")
        store.closeFile()
        XCTAssertFalse(FileManager.default.fileExists(atPath: firstExport.path))
    }

    func testCancelledExecutionImmediatelyDisablesItsPendingProposal() async throws {
        let api = makeAPI(AskUITestFixture(phase: "chat"))
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh()
        store.draft = "Create proposal"
        await store.send()
        await store.refresh()
        let proposal = try XCTUnwrap(store.proposals.first)
        XCTAssertTrue(store.canDecide(proposal))
        let execution = try XCTUnwrap(store.activeExecutions.first)
        await store.cancel(execution)
        XCTAssertFalse(store.canDecide(proposal))
        XCTAssertTrue(store.pendingProposals.isEmpty)
    }

    func testProposalExpiryAndActualResultsAcrossAllOperations() throws {
        let operations = ["channel.create", "channel.edit", "channel.delete", "channel.subscribe", "channel.unsubscribe", "follow.create", "follow.cancel"]
        for operation in operations {
            let json = """
            {"id":"p","conversationId":"c","executionId":"e","operation":"\(operation)","payload":{},
             "status":"approved","toolCallId":"call","version":3,"actionStatus":"succeeded","result":{"decision":"approve","status":"succeeded","result":{"channelId":"channel"}},"preview":{"target":{"name":"Target"}},
             "expiresAt":"2020-01-01T00:00:00Z","createdAt":"2020-01-01T00:00:00Z"}
            """
            let proposal = try JSONDecoder().decode(AskProposal.self, from: Data(json.utf8))
            XCTAssertTrue(proposal.businessSucceeded)
            XCTAssertFalse(proposal.actionable())
        }
    }

    private func makeAPI(_ fixture: AskUITestFixture) -> AskAPIClient {
        AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"),
                     transport: AskFixtureHTTPTransport(fixture: fixture))
    }
}

final class AskSSEParserTests: XCTestCase {
    func testFragmentedUTF8CRLFCommentsAndMultilineData() throws {
        let wire = ": heartbeat\r\nid: 124\r\nevent: activity.started\r\ndata: {\"title\":\"读取\",\r\ndata: \"status\":\"running\"}\r\n\r\n"
        var parser = AskSSEParser()
        var frames: [AskStreamFrame] = []
        for byte in wire.utf8 { frames += try parser.append(Data([byte])) }
        XCTAssertEqual(frames.count, 1)
        XCTAssertEqual(frames[0].id, "124")
        XCTAssertEqual(frames[0].event, "activity.started")
        let json = try JSONDecoder().decode(AskValue.self, from: frames[0].data)
        XCTAssertEqual(json["title"].string, "读取")
    }
    func testAccessRevokedWithoutIDAndSkippedEventIDs() throws {
        var parser = AskSSEParser()
        let frames = try parser.append(Data("id: 2\nevent: message.created\ndata: {}\n\nid: 80\nevent: execution.running\ndata: {}\n\nevent: access.revoked\ndata: {\"code\":\"not_found\"}\n\n".utf8))
        XCTAssertEqual(frames.map(\.id), ["2", "80", nil])
        XCTAssertEqual(frames.last?.event, "access.revoked")
    }
    func testOversizedFrameFailsClosed() {
        var parser = AskSSEParser()
        XCTAssertThrowsError(try parser.append(Data(repeating: 65, count: 1_048_577)))
    }
}
