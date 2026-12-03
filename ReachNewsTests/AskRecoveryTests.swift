import XCTest
@testable import ReachNews

@MainActor
final class AskRecoveryTests: XCTestCase {
    private func outbox() -> AskPendingJournal {
        AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("ask-recovery-\(UUID().uuidString)"))
    }

    func testConcurrentSameDraftIsSubmittedOnceWhileNewDraftRemainsSendable() async throws {
        let fixture = AskUITestFixture()
        let gate = AcceptedResponseGate(fixture: fixture)
        let client = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: gate)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: client, stream: nil, journal: outbox())
        await store.refresh()
        store.draft = "First"
        let started = expectation(description: "First response is held after durable acceptance")
        await gate.holdNext { started.fulfill() }
        let send = Task { await store.send() }
        await fulfillment(of: [started], timeout: 5)
        XCTAssertFalse(store.canSend)
        await store.send()
        store.draft = "Second draft"
        XCTAssertTrue(store.canSend)
        await gate.release()
        await send.value
        XCTAssertEqual(store.draft, "Second draft", "The old accepted request must not clear new input")
        let count = await gate.postCount
        XCTAssertEqual(count, 1)
        XCTAssertEqual(store.messages.filter { $0.role == "user" }.count, 1)
    }

    func testAcceptedMessageWithLostResponseReconcilesAndCannotResendUnderNewKey() async throws {
        let fixture = AskUITestFixture()
        let gate = AcceptedResponseGate(fixture: fixture)
        let client = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: gate)
        let journal = outbox()
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: client, stream: nil, journal: journal)
        await store.refresh()
        store.draft = "Accepted but response lost"
        await gate.loseNextResponse()
        await store.send()
        XCTAssertTrue(store.pending.isEmpty, "Reconciliation discovers the original request ID")
        XCTAssertEqual(store.draft, "")
        XCTAssertFalse(store.canSend)
        let restored = AskConversationStore(briefID: "ui-fixture-brief", api: client, stream: nil, journal: journal)
        await restored.refresh()
        XCTAssertEqual(restored.messages.filter { $0.role == "user" }.count, 1)
        let count = await gate.postCount
        XCTAssertEqual(count, 1)
    }

    func testOldIdentityResponseCannotRefillRevokedConversation() async throws {
        let fixture = AskUITestFixture()
        let gate = AcceptedResponseGate(fixture: fixture)
        let credentials = InMemoryCredentials(token: "old-account")
        let client = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: credentials, transport: gate)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: client, stream: nil, journal: outbox())
        await store.refresh()
        store.draft = "Private old message"
        let started = expectation(description: "Old response in flight")
        await gate.holdNext { started.fulfill() }
        let send = Task { await store.send() }
        await fulfillment(of: [started], timeout: 5)
        try credentials.store(token: "new-account")
        store.validateIdentity()
        await gate.release()
        await send.value
        XCTAssertTrue(store.inaccessible)
        XCTAssertTrue(store.messages.isEmpty)
        XCTAssertNil(store.conversation)
    }

    func testOldSnapshotOnlyContractFailsWithoutReturningSharedMessages() async throws {
        let api = AskAPIClient(baseURL: BaseURLDefaults.url, credentials: InMemoryCredentials(token: "test"),
                               transport: StubTransport(json: "{\"items\":[{\"message\":\"shared history\"}],\"nextCursor\":null}"))
        let store = AskConversationStore(briefID: "b", api: api, stream: nil, journal: outbox())
        await store.refresh()
        XCTAssertTrue(store.messages.isEmpty)
        XCTAssertNil(store.conversation)
        XCTAssertEqual(store.errorKey, "ask.private.unavailable")
    }

    func testJournalNeverRestoresAnotherIdentityOrBrief() throws {
        let journal = outbox()
        try journal.save(AskPendingJournal.Entry(pending: [AskPendingMessage(id: "stable", text: "Private")]), identity: "identity-a", briefID: "brief-a")
        XCTAssertEqual(journal.load(identity: "identity-a", briefID: "brief-a").pending.first?.id, "stable")
        XCTAssertTrue(journal.load(identity: "identity-b", briefID: "brief-a").pending.isEmpty)
        XCTAssertTrue(journal.load(identity: "identity-a", briefID: "brief-b").pending.isEmpty)
    }
}

private actor AcceptedResponseGate: HTTPTransporting {
    let fixture: AskUITestFixture
    private var shouldLose = false
    private var onHold: (@Sendable () -> Void)?
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var postCount = 0
    init(fixture: AskUITestFixture) { self.fixture = fixture }
    func holdNext(_ signal: @escaping @Sendable () -> Void) { onHold = signal }
    func loseNextResponse() { shouldLose = true }
    func release() { continuation?.resume(); continuation = nil }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let response = try fixture.response(request)
        if request.httpMethod == "POST", request.url!.path.hasSuffix("/ask") {
            postCount += 1
            if shouldLose { shouldLose = false; throw URLError(.networkConnectionLost) }
            if let signal = onHold {
                onHold = nil
                await withCheckedContinuation { held in continuation = held; signal() }
            }
        }
        return response
    }
}
