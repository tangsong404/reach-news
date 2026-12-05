import XCTest
@testable import ReachNews

/// Uses the real Store and API clients against a private, in-memory v3 server.
/// The protocol decorator only controls delayed/stale responses, never Store internals.
@MainActor
final class AskAgentStoreTests: XCTestCase {
    private struct Harness {
        let store: AskAgentStore
        let api: ControlledAgentAPI
        let transport: StubTransport
    }

    private func harness(phase: String? = nil) -> Harness {
        let fixture = AskAgentUITestFixture(phase: phase)
        let transport = StubTransport { request in
            let (data, response) = try fixture.response(request)
            return (response.statusCode, data)
        }
        // Synthetic in-memory credentials only; no Keychain or external transport.
        let credentials = InMemoryCredentials(token: "agent-store-synthetic")
        let url = URL(string: "https://ui-fixture.invalid")!
        let api = ControlledAgentAPI(AskAgentAPIClient(baseURL: url, credentials: credentials, transport: transport))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ask-agent-store-tests-\(UUID().uuidString)", isDirectory: true)
        let store = AskAgentStore(api: api,
                                  legacy: AskAPIClient(baseURL: url, credentials: credentials, transport: transport),
                                  stream: nil,
                                  journal: AskPendingJournal(directory: root.appendingPathComponent("journal")),
                                  operationDirectory: root.appendingPathComponent("operations"))
        addTeardownBlock {
            // root is an exact per-test UUID child, never a shared application directory.
            guard root.deletingLastPathComponent().standardizedFileURL == FileManager.default.temporaryDirectory.standardizedFileURL,
                  root.lastPathComponent.hasPrefix("ask-agent-store-tests-") else { return }
            if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
        }
        return Harness(store: store, api: api, transport: transport)
    }

    private func activate(_ store: AskAgentStore) async {
        await store.activate()
        // stream:nil starts polling too. Stop it after every activation/operation,
        // in addition to each test's defer, so races are explicitly controlled.
        store.suspend()
    }

    private func state(_ original: AskAgentState, revision: Int, epoch: String? = nil, phase: String = "idle") -> AskAgentState {
        AskAgentState(agentId: original.agentId, conversationId: original.conversationId,
                      epoch: epoch ?? original.epoch, revision: revision, phase: phase, queueCount: 0,
                      activeExecutionId: nil, waitingRequestId: nil, runningActivity: nil)
    }

    private func statusFrame(id: Int, payload: AskAgentState) throws -> AskStreamFrame {
        var state: [String: Any] = [
            "agentId": payload.agentId,
            "conversationId": payload.conversationId as Any? ?? NSNull(),
            "epoch": payload.epoch, "revision": payload.revision, "phase": payload.phase,
            "queueCount": payload.queueCount,
            "activeExecutionId": payload.activeExecutionId as Any? ?? NSNull(),
            "waitingRequestId": payload.waitingRequestId as Any? ?? NSNull(),
            "runningActivity": NSNull()
        ]
        if let activity = payload.runningActivity {
            state["runningActivity"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(activity))
        }
        if let lastError = payload.lastError { state["lastError"] = lastError }
        let event: [String: Any] = ["id": id, "type": "agent.status", "payload": state, "createdAt": "2026-12-04T00:00:00.000Z"]
        return AskStreamFrame(id: String(id), event: "agent.status", data: try JSONSerialization.data(withJSONObject: event))
    }

    func testBootstrapAndSaveShareAgentWithoutSourceRootOrContextReplacement() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        XCTAssertTrue(h.store.available)
        XCTAssertFalse(h.store.restricted)
        let agent = try XCTUnwrap(h.store.agent)
        let chat = try XCTUnwrap(h.store.chat)
        XCTAssertEqual(chat.conversation?.kind, "agent")
        XCTAssertNil(chat.conversation?.briefId)

        await h.store.perform("save", name: "Saved without switching")
        h.store.suspend()
        XCTAssertNil(h.store.errorKey)
        XCTAssertEqual(h.store.agent?.id, agent.id)
        XCTAssertEqual(h.store.agent?.activeConversationId, agent.activeConversationId)
        XCTAssertEqual(h.store.agent?.contextGeneration, agent.contextGeneration)
        XCTAssertTrue(h.store.chat === chat)
        await h.store.loadArchives(reset: true)
        XCTAssertEqual(h.store.archives.map(\.name), ["Saved without switching"])
        XCTAssertTrue(h.transport.recorded.allSatisfy { !$0.url.path.contains("/briefs/") })
        let request = try XCTUnwrap(h.transport.recorded.first { $0.method == "POST" })
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.body)) as? [String: Any])
        XCTAssertEqual(body["expectedConversationId"] as? String, agent.activeConversationId)
        XCTAssertNil(body["sourceBriefId"])
        XCTAssertNil(body["sourceRoot"])
    }

    func testClearReplacesContextButKeepsAgentAndPrompt() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        try await h.store.updatePrompt("Persistent personal instructions", expectedVersion: 1)
        let before = try XCTUnwrap(h.store.agent)
        let oldChat = try XCTUnwrap(h.store.chat)
        oldChat.draft = "Unsaved old context draft"
        await h.store.perform("clear")
        h.store.suspend()
        XCTAssertNil(h.store.errorKey)
        XCTAssertEqual(h.store.agent?.id, before.id)
        XCTAssertEqual(h.store.agent?.userPrompt, before.userPrompt)
        XCTAssertEqual(h.store.agent?.promptVersion, before.promptVersion)
        XCTAssertEqual(h.store.agent?.contextGeneration, before.contextGeneration + 1)
        XCTAssertNotEqual(h.store.agent?.activeConversationId, before.activeConversationId)
        XCTAssertFalse(h.store.chat === oldChat)
        XCTAssertEqual(h.store.chat?.draft, "")
        XCTAssertTrue(h.store.chat?.messages.isEmpty == true)
    }

    func testArchiveAndRestoreCopyMaterialsIntoNewContextWithoutMutatingArchive() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let chat = try XCTUnwrap(h.store.chat)
        chat.draft = "A fictional archived question"
        await chat.send()
        await activate(h.store) // Default fixture completes its canned reply on the next read.
        XCTAssertFalse(h.store.busy)
        let originalTexts = try XCTUnwrap(h.store.chat).messages.map(\.text)
        XCTAssertFalse(originalTexts.isEmpty)
        let originalID = h.store.agent?.activeConversationId
        await h.store.perform("archive", name: "Read only materials")
        h.store.suspend()
        XCTAssertNil(h.store.errorKey)
        XCTAssertNotEqual(h.store.agent?.activeConversationId, originalID)
        XCTAssertTrue(h.store.chat?.messages.isEmpty == true)
        await h.store.loadArchives(reset: true)
        let snapshot = try XCTUnwrap(h.store.archives.first)
        let frozen = try await h.store.archiveDetail(snapshot.id)
        XCTAssertTrue(frozen.readOnly)
        XCTAssertEqual(frozen.messages.map(\.text), originalTexts)
        let emptyContext = h.store.agent?.activeConversationId
        await h.store.perform("restore", snapshotID: snapshot.id)
        h.store.suspend()
        XCTAssertNil(h.store.errorKey)
        XCTAssertNotEqual(h.store.agent?.activeConversationId, emptyContext)
        XCTAssertNotEqual(h.store.agent?.activeConversationId, originalID)
        XCTAssertEqual(h.store.chat?.messages.map(\.text), originalTexts)
        let unchanged = try await h.store.archiveDetail(snapshot.id)
        XCTAssertEqual(unchanged.messages, frozen.messages)
        XCTAssertEqual(unchanged.eventHighWater, frozen.eventHighWater)
        XCTAssertTrue(h.store.chat?.executions.isEmpty == true, "Restore copies text, not live execution leases")
    }

    func testRestrictedContextRejectsSaveArchiveRestoreButAllowsClearRecovery() async throws {
        let h = harness(); defer { h.store.suspend() }
        let initial = try await h.api.base.bootstrap()
        h.api.bootstrapOverride = AskAgentBootstrap(protocolVersion: initial.protocolVersion,
                                                  capabilities: initial.capabilities, agent: initial.agent,
                                                  state: initial.state, context: nil)
        await activate(h.store)
        XCTAssertTrue(h.store.restricted)
        XCTAssertNil(h.store.chat)
        XCTAssertTrue(h.store.canManage)
        for action in ["save", "archive", "restore"] {
            await h.store.perform(action, snapshotID: action == "restore" ? "snapshot-not-read" : nil)
            XCTAssertEqual(h.store.errorKey, "agent.restricted")
        }
        XCTAssertTrue(h.transport.recorded.allSatisfy { $0.method != "POST" })
        h.api.bootstrapOverride = nil
        await h.store.perform("clear")
        h.store.suspend()
        XCTAssertNil(h.store.errorKey)
        XCTAssertFalse(h.store.restricted)
        XCTAssertNotNil(h.store.chat)
        XCTAssertEqual(h.store.agent?.contextGeneration, initial.agent.contextGeneration + 1)
    }

    func testBusyContextManagementNeverImplicitlyCancelsOrDecides() async throws {
        let h = harness(phase: "chat"); defer { h.store.suspend() }
        await activate(h.store)
        let chat = try XCTUnwrap(h.store.chat)
        chat.draft = "Fictional pending approval"
        await chat.send()
        await activate(h.store)
        XCTAssertTrue(h.store.busy)
        XCTAssertFalse(h.store.canManage)
        let contextID = h.store.agent?.activeConversationId
        let postCount = h.transport.recorded.filter { $0.method == "POST" }.count
        for action in ["save", "clear", "archive", "restore"] {
            await h.store.perform(action, snapshotID: action == "restore" ? "snapshot-not-read" : nil)
        }
        XCTAssertEqual(h.store.agent?.activeConversationId, contextID)
        XCTAssertEqual(h.transport.recorded.filter { $0.method == "POST" }.count, postCount)
        XCTAssertFalse(h.transport.recorded.contains { $0.url.path.hasSuffix("/cancel") || $0.url.path.hasSuffix("/decision") })
        XCTAssertEqual(h.store.state?.phase, "waiting_approval")
    }

    func testPromptConflictThrowsAndRefreshesLatestAgentWithoutLosingLocalDraft() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let chat = try XCTUnwrap(h.store.chat)
        chat.draft = "Keep local unsent question"
        let localPrompt = "My unsaved editor text" // Owned by the editor, not the Store.
        let latest = try await h.api.base.updatePrompt(prompt: "Concurrent remote edit", expectedVersion: 1)
        do {
            try await h.store.updatePrompt(localPrompt, expectedVersion: 1)
            XCTFail("A stale prompt version must not silently overwrite the server")
        } catch {
            XCTAssertEqual(error as? AskClientError, .server("prompt_version_conflict"))
        }
        XCTAssertEqual(h.store.agent, latest)
        // A rejected save is thrown back to the editor; the Store does not own or
        // replace its prompt buffer. The Store-owned chat draft must also survive.
        XCTAssertEqual(chat.draft, "Keep local unsent question")
        XCTAssertTrue(h.store.chat === chat)
    }

    func testLifecycleCancellationDoesNotBecomeOfflineButRealFailureStillDoes() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let original = h.store.state
        h.api.bootstrapHandler = { throw CancellationError() }
        await h.store.activate()
        XCTAssertNil(h.store.errorKey, "A page/task cancellation is not a network failure")
        XCTAssertEqual(h.store.state, original)
        XCTAssertFalse(h.store.loading)
        h.api.stateHandler = { throw CancellationError() }
        await h.store.refreshState()
        XCTAssertNil(h.store.errorKey, "Stopping status observation must not leave a cached No network banner")
        h.api.bootstrapHandler = { throw AskClientError.transport }
        await h.store.activate()
        XCTAssertEqual(h.store.errorKey, "error.offline", "A genuine completed transport failure must still be visible")
        XCTAssertFalse(h.store.loading)
    }

    func testCancelledEntryIgnoresLateSuccessfulBootstrapWithoutStartingObservation() async throws {
        let h = harness(); defer { h.store.suspend() }
        let bootstrap = try await h.api.base.bootstrap()
        var response: CheckedContinuation<AskAgentBootstrap, Never>?
        let started = expectation(description: "entry bootstrap held")
        h.api.bootstrapHandler = {
            await withCheckedContinuation { continuation in response = continuation; started.fulfill() }
        }
        let entering = Task { await h.store.activate() }
        await fulfillment(of: [started], timeout: 2)
        entering.cancel()
        response?.resume(returning: bootstrap)
        await entering.value
        XCTAssertNil(h.store.agent)
        XCTAssertNil(h.store.state)
        XCTAssertNil(h.store.chat)
        XCTAssertNil(h.store.errorKey)
        XCTAssertFalse(h.store.loading)
        XCTAssertFalse(h.store.available)
    }

    func testCancelledEntryDuringContextReadDoesNotRestartStatusObservation() async throws {
        let h = harness(); defer { h.store.suspend() }
        let bootstrap = try await h.api.base.bootstrap()
        let context = try await h.api.base.context(conversationID: bootstrap.agent.activeConversationId)
        var response: CheckedContinuation<AskSnapshot, Never>?
        let started = expectation(description: "context read held after successful bootstrap")
        h.api.contextHandler = { _, _ in
            await withCheckedContinuation { continuation in response = continuation; started.fulfill() }
        }
        let entering = Task { await h.store.activate() }
        await fulfillment(of: [started], timeout: 2)
        entering.cancel()
        h.store.suspend()
        response?.resume(returning: context)
        await entering.value
        XCTAssertFalse(h.store.isObservingStatus, "A cancelled page must not start a new observer after a late context response")
        XCTAssertFalse(h.store.loading)
        XCTAssertNil(h.store.errorKey)
        XCTAssertNil(h.store.chat?.errorKey)
    }

    func testArchiveReadRejectsLateAvailablePayloadAfterSameEpochAccessRevocation() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        await h.store.perform("save", name: "Safe snapshot")
        h.store.suspend()
        let list = try await h.api.base.archives()
        let id = try XCTUnwrap(list.items.first?.id)
        let detail = try await h.api.base.archiveDetail(id: id)
        let baseline = try XCTUnwrap(h.store.state)
        var gate: CheckedContinuation<AskContextArchiveDetail, Never>?
        let started = expectation(description: "archive detail held")
        h.api.archiveDetailHandler = { _ in await withCheckedContinuation { gate = $0; started.fulfill() } }
        let reading = Task { try await h.store.readArchiveRecord(id) }
        await fulfillment(of: [started], timeout: 2)
        let revoked = AskAgentState(agentId: baseline.agentId, conversationId: nil, epoch: baseline.epoch,
                                    revision: baseline.revision + 1, phase: "restricted", queueCount: 0,
                                    activeExecutionId: nil, waitingRequestId: nil, runningActivity: nil)
        _ = try await h.store.consumeStatusFrame(statusFrame(id: 901, payload: revoked))
        gate?.resume(returning: detail)
        do { _ = try await reading.value; XCTFail("A stale available payload must not resurrect revoked material") }
        catch { XCTAssertTrue(error is AskChatReadError || error as? AskClientError == .inaccessible) }
        XCTAssertTrue(h.store.restricted)
    }

    func testCurrentReadRechecksAclAfterTheFinalOwnerGet() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let owner = try XCTUnwrap(h.store.agent)
        let baseline = try XCTUnwrap(h.store.state)
        var reads = 0
        var gate: CheckedContinuation<AskAgent, Never>?
        let finalRead = expectation(description: "final owner get held")
        h.api.agentHandler = {
            reads += 1
            if reads == 2 { return await withCheckedContinuation { gate = $0; finalRead.fulfill() } }
            return owner
        }
        let reading = Task { try await h.store.readCurrentRecord() }
        await fulfillment(of: [finalRead], timeout: 2)
        let revoked = AskAgentState(agentId: baseline.agentId, conversationId: nil, epoch: baseline.epoch,
                                    revision: baseline.revision + 1, phase: "restricted", queueCount: 0,
                                    activeExecutionId: nil, waitingRequestId: nil, runningActivity: nil)
        _ = try await h.store.consumeStatusFrame(statusFrame(id: 902, payload: revoked))
        gate?.resume(returning: owner)
        do { _ = try await reading.value; XCTFail("Final publication must recheck the local revocation epoch") }
        catch { XCTAssertTrue(error is AskChatReadError || error as? AskClientError == .inaccessible) }
    }

    func testBackgroundedContextLoadCannotRestartObserversAndForegroundReadOnlyResumes() async throws {
        let h = harness(); defer { h.store.suspend() }
        let owner = UUID()
        h.store.setVisible(true, owner: owner)
        let boot = try await h.api.base.bootstrap()
        let context = try await h.api.base.context(conversationID: boot.agent.activeConversationId)
        var gate: CheckedContinuation<AskSnapshot, Never>?
        let started = expectation(description: "visible context request held")
        h.api.contextHandler = { _, _ in await withCheckedContinuation { gate = $0; started.fulfill() } }
        let loading = Task { await h.store.activate() }
        await fulfillment(of: [started], timeout: 2)
        h.store.setSceneActive(false)
        gate?.resume(returning: context)
        await loading.value
        XCTAssertFalse(h.store.canObserve(owner: owner))
        XCTAssertFalse(h.store.isObservingStatus)
        h.api.contextHandler = nil
        h.store.setSceneActive(true)
        await h.store.activate()
        XCTAssertTrue(h.store.canObserve(owner: owner))
        XCTAssertTrue(h.store.isObservingStatus)
        h.store.chat?.resumeReadOnlyObservation()
        XCTAssertTrue(h.transport.recorded.allSatisfy { $0.method == "GET" })
        h.store.setVisible(false, owner: owner)
        XCTAssertFalse(h.store.isObservingStatus)
    }

    func testVisibleOwnerReleaseDoesNotStopAnotherVisibleManagementPage() async throws {
        let h = harness(); defer { h.store.suspend() }; await activate(h.store)
        let first = UUID(), second = UUID()
        h.store.setVisible(true, owner: first); h.store.setVisible(true, owner: second)
        h.store.setVisible(false, owner: first)
        XCTAssertTrue(h.store.isObservingStatus)
        h.store.setVisible(false, owner: second)
        XCTAssertFalse(h.store.isObservingStatus)
    }

    func testConcurrentReentryWaitsForCancelledInitialLoadAndObtainsItsOwnBaseline() async throws {
        let h = harness(); defer { h.store.suspend() }
        let boot = try await h.api.base.bootstrap()
        var gate: CheckedContinuation<AskAgentBootstrap, Never>?
        let started = expectation(description: "first entry held")
        h.api.bootstrapHandler = { await withCheckedContinuation { gate = $0; started.fulfill() } }
        let first = Task { await h.store.activate() }
        await fulfillment(of: [started], timeout: 2)
        let secondStarted = expectation(description: "second entry requested")
        let second = Task { secondStarted.fulfill(); await h.store.activate() }
        await fulfillment(of: [secondStarted], timeout: 2)
        first.cancel(); h.api.bootstrapHandler = nil
        gate?.resume(returning: boot)
        await first.value; await second.value
        XCTAssertTrue(h.store.available)
        XCTAssertNotNil(h.store.chat?.conversation)
        XCTAssertNil(h.store.errorKey)
        XCTAssertFalse(h.store.loading)
    }

    func testDelayedBootstrapPreservesNewerPromptWithTheSameStatusRevision() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let old = try await h.api.base.bootstrap()
        var response: CheckedContinuation<AskAgentBootstrap, Never>?
        let started = expectation(description: "old bootstrap delayed")
        h.api.bootstrapHandler = {
            await withCheckedContinuation { continuation in response = continuation; started.fulfill() }
        }
        let reading = Task { await h.store.activate() }
        await fulfillment(of: [started], timeout: 2)
        try await h.store.updatePrompt("Newer personal instructions", expectedVersion: old.agent.promptVersion)
        XCTAssertEqual(h.store.agent?.promptVersion, old.agent.promptVersion + 1)
        response?.resume(returning: old)
        await reading.value
        h.store.suspend()
        XCTAssertEqual(h.store.agent?.userPrompt, "Newer personal instructions")
        XCTAssertEqual(h.store.agent?.promptVersion, old.agent.promptVersion + 1)
        XCTAssertEqual(h.store.agent?.activeConversationId, old.agent.activeConversationId)
        XCTAssertEqual(h.store.state?.epoch, old.state.epoch)
    }

    func testHistoricalReceiptCannotSwitchCurrentContextBack() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let oldAgent = try XCTUnwrap(h.store.agent)
        let oldReceipt = try await h.api.base.save(name: "Historical", requestID: "historical-save", expectedConversationID: oldAgent.activeConversationId)
        _ = try await h.api.base.clear(requestID: "remote-clear", expectedConversationID: oldAgent.activeConversationId)
        await activate(h.store)
        let current = try XCTUnwrap(h.store.agent)
        let chat = try XCTUnwrap(h.store.chat)
        h.api.saveOverride = oldReceipt
        await h.store.perform("save", name: "Historical")
        h.store.suspend()
        XCTAssertNil(h.store.errorKey)
        XCTAssertEqual(h.store.agent, current)
        XCTAssertEqual(h.store.state?.epoch, current.id + ":" + String(current.contextGeneration))
        XCTAssertTrue(h.store.chat === chat)
        XCTAssertNotEqual(h.store.chat?.conversation?.id, oldReceipt.conversation.id)
    }

    func testInitialQuestionUsesBoundContextBeforeItsFirstSnapshotArrives() async throws {
        let fixture = AskAgentUITestFixture()
        let transport = StubTransport { request in
            let (data, response) = try fixture.response(request)
            return (response.statusCode, data)
        }
        let credentials = InMemoryCredentials(token: "synthetic-initial-source")
        let url = URL(string: "https://ui-fixture.invalid")!
        let bootstrap = try await AskAgentAPIClient(baseURL: url, credentials: credentials, transport: transport).bootstrap()
        let journal = AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("agent-initial-\(UUID().uuidString)"))
        let chat = AskConversationStore(briefID: "ui-fixture-brief", api: AskAPIClient(baseURL: url, credentials: credentials, transport: transport), stream: nil,
                                        journal: journal, isAgentContext: true, boundConversationID: bootstrap.agent.activeConversationId)
        defer { chat.suspendObservation() }
        XCTAssertNil(chat.conversation)
        await chat.activate(initialQuestion: "Initial sourced question", requestID: "stable-initial-id", sourceBriefID: "ui-fixture-brief")
        XCTAssertNil(chat.errorKey)
        XCTAssertEqual(chat.executions.first?.requestId, "stable-initial-id")
        XCTAssertEqual(chat.messages.first?.text, "Initial sourced question")
    }

    func testUnacceptedPendingMessageCannotBeReplayedIntoClearedContext() async throws {
        let fixture = AskAgentUITestFixture()
        var messagePosts = 0
        let transport = StubTransport { request in
            if request.url?.path == "/api/v1/ask/messages" && request.httpMethod == "POST" {
                messagePosts += 1
                throw URLError(.networkConnectionLost)
            }
            let (data, response) = try fixture.response(request)
            return (response.statusCode, data)
        }
        let credentials = InMemoryCredentials(token: "synthetic-cross-context-pending")
        let url = URL(string: "https://ui-fixture.invalid")!
        let api = AskAgentAPIClient(baseURL: url, credentials: credentials, transport: transport)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("agent-old-pending-\(UUID().uuidString)")
        let store = AskAgentStore(api: api, legacy: AskAPIClient(baseURL: url, credentials: credentials, transport: transport), stream: nil,
                                  journal: AskPendingJournal(directory: root.appendingPathComponent("journal")), operationDirectory: root.appendingPathComponent("operations"))
        defer { store.suspend() }
        await activate(store)
        let old = try XCTUnwrap(store.agent?.activeConversationId)
        let chat = try XCTUnwrap(store.chat)
        chat.draft = "Do not replay after clear"
        await chat.send(sourceBriefID: "ui-fixture-brief")
        XCTAssertEqual(chat.pending.count, 1)
        _ = try await api.clear(requestID: "another-device-cleared", expectedConversationID: old)
        await activate(store)
        let current = try XCTUnwrap(store.chat)
        XCTAssertNotEqual(current.conversation?.id, old)
        let pending = try XCTUnwrap(current.pending.first)
        XCTAssertEqual(pending.expectedConversationId, old)
        await current.retry(pending)
        XCTAssertEqual(messagePosts, 1, "A retry must never first-send an old context message into a new one")
        XCTAssertEqual(current.errorKey, "agent.contextChanged")
        current.discardLocalPending(pending)
        XCTAssertTrue(current.pending.isEmpty)
    }

    func testEachMessageFreezesItsExplicitSourceWithoutInheritingPreviousBrief() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let chat = try XCTUnwrap(h.store.chat)
        chat.draft = "With source"
        await chat.send(sourceBriefID: "ui-fixture-brief")
        chat.draft = "Without source"
        await chat.send(sourceBriefID: nil)
        let messages = h.transport.recorded.filter { $0.method == "POST" && $0.url.path == "/api/v1/ask/messages" }
        XCTAssertEqual(messages.count, 2)
        let first = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(messages.first?.body)) as? [String: Any])
        let last = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(messages.last?.body)) as? [String: Any])
        XCTAssertEqual(first["sourceBriefId"] as? String, "ui-fixture-brief")
        XCTAssertTrue(last["sourceBriefId"] is NSNull)
    }

    func testLocallyInvalidSnapshotNameDoesNotPoisonFutureContextOperations() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let old = h.store.agent?.activeConversationId
        await h.store.perform("save", name: String(repeating: "x", count: 241))
        XCTAssertEqual(h.store.errorKey, "ask.private.invalidInput")
        XCTAssertFalse(h.transport.recorded.contains { $0.method == "POST" })
        await h.store.perform("clear")
        h.store.suspend()
        XCTAssertNil(h.store.errorKey)
        XCTAssertNotEqual(h.store.agent?.activeConversationId, old)
    }

    func testContextOperationLocksSharedComposerUntilReceiptIsReconciled() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let agent = try XCTUnwrap(h.store.agent)
        let receipt = try await h.api.base.save(name: "Saved", requestID: "fixed", expectedConversationID: agent.activeConversationId)
        let chat = try XCTUnwrap(h.store.chat)
        var gate: CheckedContinuation<AskSaveReceipt, Never>?
        let started = expectation(description: "context write suspended")
        h.api.saveHandler = {
            await withCheckedContinuation { continuation in gate = continuation; started.fulfill() }
        }
        let saving = Task { await h.store.perform("save", name: "Saved") }
        await fulfillment(of: [started], timeout: 2)
        chat.draft = "Must not enter a replacement context"
        XCTAssertFalse(chat.canSend)
        await chat.send(sourceBriefID: nil)
        XCTAssertFalse(h.transport.recorded.contains { $0.url.path == "/api/v1/ask/messages" })
        gate?.resume(returning: receipt)
        await saving.value
        h.store.suspend()
        XCTAssertFalse(chat.contextWriteLocked)
    }

    func testAgentStatusFramesUseStrictWireGateBeforeChangingStateOrCursor() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let baseline = try XCTUnwrap(h.store.state)
        let encoded = try statusFrame(id: 701, payload: state(baseline, revision: baseline.revision + 1, phase: "running")).data
        XCTAssertNoThrow(try AskV3Wire.validate(encoded, kind: "statusEvent"))
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        let mutations: [(String, ([String: Any]) -> [String: Any])] = [
            ("wrong event type", { value in var copy = value; copy["type"] = "message.created"; return copy }),
            ("missing required nullable", { value in
                var copy = value; var payload = copy["payload"] as! [String: Any]
                payload.removeValue(forKey: "waitingRequestId"); copy["payload"] = payload; return copy
            }),
            ("invented state timestamp", { value in
                var copy = value; var payload = copy["payload"] as! [String: Any]
                payload["timestamp"] = "2026-12-04T00:00:00.000Z"; copy["payload"] = payload; return copy
            }),
            ("boolean revision", { value in
                var copy = value; var payload = copy["payload"] as! [String: Any]
                payload["revision"] = true; copy["payload"] = payload; return copy
            }),
            ("boolean queue count", { value in
                var copy = value; var payload = copy["payload"] as! [String: Any]
                payload["queueCount"] = false; copy["payload"] = payload; return copy
            })
        ]
        for (label, mutation) in mutations {
            let frame = AskStreamFrame(id: "701", event: "agent.status", data: try JSONSerialization.data(withJSONObject: mutation(original)))
            do {
                _ = try await h.store.consumeStatusFrame(frame)
                XCTFail("Must reject \(label)")
            } catch { XCTAssertEqual(error as? AskClientError, .protocolMismatch, label) }
            XCTAssertEqual(h.store.state, baseline, label)
            XCTAssertEqual(h.store.agentEventID, 0, label)
        }
        let mismatchedHeader = AskStreamFrame(id: "702", event: "agent.status", data: encoded)
        do {
            _ = try await h.store.consumeStatusFrame(mismatchedHeader)
            XCTFail("SSE ID must match its persistent envelope")
        } catch { XCTAssertEqual(error as? AskClientError, .protocolMismatch) }
        XCTAssertEqual(h.store.state, baseline)
        XCTAssertEqual(h.store.agentEventID, 0)
    }

    func testOnlyCurrentAgentEpochAndRevisionCanAdvanceStatusCursor() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let initial = try XCTUnwrap(h.store.state)
        let current = state(initial, revision: initial.revision + 2, phase: "running")
        func frame(id: Int, payload: AskAgentState) throws -> AskStreamFrame {
            try statusFrame(id: id, payload: payload)
        }
        let consumed = try await h.store.consumeStatusFrame(frame(id: 801, payload: current))
        XCTAssertTrue(consumed)
        XCTAssertEqual(h.store.state, current)
        XCTAssertEqual(h.store.agentEventID, 801)
        let stale = try await h.store.consumeStatusFrame(frame(id: 802, payload: state(initial, revision: initial.revision, phase: "queued")))
        XCTAssertFalse(stale)
        let foreign = AskAgentState(agentId: "another-owner-agent", conversationId: initial.conversationId,
                                    epoch: initial.epoch, revision: current.revision + 1, phase: "idle", queueCount: 0,
                                    activeExecutionId: nil, waitingRequestId: nil, runningActivity: nil)
        let foreignConsumed = try await h.store.consumeStatusFrame(frame(id: 803, payload: foreign))
        XCTAssertFalse(foreignConsumed)
        let differentEpoch = try await h.store.consumeStatusFrame(frame(id: 804, payload: state(initial, revision: current.revision + 1, epoch: initial.agentId + ":999")))
        XCTAssertFalse(differentEpoch)
        XCTAssertEqual(h.store.state, current)
        XCTAssertEqual(h.store.agentEventID, 801, "Rejected or stale state cannot consume another cursor position")
    }

    func testContextChangedRefreshesCurrentPointerButPreservesErrorUntilExplicitNewDecision() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let original = try XCTUnwrap(h.store.agent)
        let switched = try await h.api.base.clear(requestID: "another-device-switch", expectedConversationID: original.activeConversationId)
        await h.store.perform("save", name: "Review after remote switch")
        h.store.suspend()
        XCTAssertEqual(h.store.errorKey, "agent.contextChanged")
        XCTAssertEqual(h.store.agent?.activeConversationId, switched.agent.activeConversationId)
        XCTAssertEqual(h.store.chat?.conversation?.id, switched.agent.activeConversationId)
        let firstSaves = h.transport.recorded.filter { $0.method == "POST" && $0.url.path == "/api/v1/ask/snapshots" }
        XCTAssertEqual(firstSaves.count, 1, "Refreshing a changed context must not automatically reissue the mutation")
        let firstBody = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(firstSaves.first?.body)) as? [String: Any])
        XCTAssertEqual(firstBody["expectedConversationId"] as? String, original.activeConversationId)

        await h.store.perform("save", name: "New explicit reviewed decision")
        h.store.suspend()
        XCTAssertNil(h.store.errorKey)
        let saves = h.transport.recorded.filter { $0.method == "POST" && $0.url.path == "/api/v1/ask/snapshots" }
        XCTAssertEqual(saves.count, 2)
        let secondBody = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(saves.last?.body)) as? [String: Any])
        XCTAssertEqual(secondBody["expectedConversationId"] as? String, switched.agent.activeConversationId)
        XCTAssertNotEqual(secondBody["requestId"] as? String, firstBody["requestId"] as? String)
    }

    func testSourceRevocationIsNotTreatedAsContextChangedOrFollowedByPrivateRefresh() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let initialReads = h.transport.recorded.filter { $0.method == "GET" }.count
        h.api.saveFailure = .server("source_access_revoked")
        await h.store.perform("save", name: "Restricted write")
        h.store.suspend()
        XCTAssertEqual(h.store.errorKey, "agent.restricted")
        XCTAssertEqual(h.transport.recorded.filter { $0.method == "GET" }.count, initialReads,
                       "A source ACL rejection must not trigger a retry reading the private context")
    }

    func testRevisionAndEpochCannotRegressAndLateIdentityResponseCannotRefillState() async throws {
        let h = harness(); defer { h.store.suspend() }
        await activate(h.store)
        let initial = try XCTUnwrap(h.store.state)
        h.api.stateOverride = state(initial, revision: initial.revision + 10)
        await h.store.refreshState()
        XCTAssertEqual(h.store.state?.revision, initial.revision + 10)
        h.api.stateOverride = state(initial, revision: initial.revision, phase: "running")
        await h.store.refreshState()
        XCTAssertEqual(h.store.state?.revision, initial.revision + 10)
        XCTAssertFalse(h.store.busy)
        h.api.stateOverride = state(initial, revision: initial.revision + 100, epoch: "another-agent:99", phase: "running")
        await h.store.refreshState()
        h.store.suspend()
        XCTAssertEqual(h.store.state?.epoch, initial.epoch)
        XCTAssertEqual(h.store.state?.revision, initial.revision + 10)

        // A continuation is an explicit deterministic gate; no sleeps or timing assumptions.
        var response: CheckedContinuation<AskAgentState, Never>?
        let started = expectation(description: "state request is suspended")
        h.api.stateHandler = {
            await withCheckedContinuation { continuation in
                response = continuation
                started.fulfill()
            }
        }
        let pending = Task { await h.store.refreshState() }
        await fulfillment(of: [started], timeout: 2)
        h.api.identityOverride = "different-synthetic-owner"
        h.store.validateIdentity()
        XCTAssertNil(h.store.agent)
        XCTAssertNil(h.store.state)
        response?.resume(returning: state(initial, revision: initial.revision + 200, phase: "running"))
        await pending.value
        XCTAssertNil(h.store.agent)
        XCTAssertNil(h.store.state)
        XCTAssertNil(h.store.chat)
        XCTAssertFalse(h.store.available)
    }
}

/// All ordinary requests still pass through the real wire validator and fixture transport.
private final class ControlledAgentAPI: AskAgentServing {
    let base: AskAgentAPIClient
    var identityOverride: String?
    var identity: String? { identityOverride ?? base.identity }
    var bootstrapOverride: AskAgentBootstrap?
    var archiveDetailHandler: ((String) async throws -> AskContextArchiveDetail)?
    var agentHandler: (() async throws -> AskAgent)?
    var contextHandler: ((String, AskCursors) async throws -> AskSnapshot)?
    var bootstrapHandler: (() async throws -> AskAgentBootstrap)?
    var stateOverride: AskAgentState?
    var stateHandler: (() async throws -> AskAgentState)?
    var saveOverride: AskSaveReceipt?
    var saveFailure: AskClientError?
    var saveHandler: (() async -> AskSaveReceipt)?
    init(_ base: AskAgentAPIClient) { self.base = base }
    func bootstrap() async throws -> AskAgentBootstrap {
        if let bootstrapHandler { return try await bootstrapHandler() }
        if let bootstrapOverride { return bootstrapOverride }
        return try await base.bootstrap()
    }
    func context(conversationID: String, cursors: AskCursors) async throws -> AskSnapshot {
        if let contextHandler { return try await contextHandler(conversationID, cursors) }
        return try await base.context(conversationID: conversationID, cursors: cursors)
    }
    func enqueue(text: String, requestID: String, sourceBriefID: String?) async throws -> AskAgentMessageReceipt { try await base.enqueue(text: text, requestID: requestID, sourceBriefID: sourceBriefID) }
    func agent() async throws -> AskAgent {
        if let agentHandler { return try await agentHandler() }
        return try await base.agent()
    }
    func updatePrompt(prompt: String, expectedVersion: Int) async throws -> AskAgent { try await base.updatePrompt(prompt: prompt, expectedVersion: expectedVersion) }
    func state() async throws -> AskAgentState {
        if let stateHandler { return try await stateHandler() }
        if let stateOverride { return stateOverride }
        return try await base.state()
    }
    func statusEvents(after: Int) async throws -> AskAgentEventPage { try await base.statusEvents(after: after) }
    func statusEventRequest(after: Int) throws -> URLRequest { try base.statusEventRequest(after: after) }
    func archives(after: String?) async throws -> AskContextArchiveList { try await base.archives(after: after) }
    func archiveDetail(id: String) async throws -> AskContextArchiveDetail {
        if let archiveDetailHandler { return try await archiveDetailHandler(id) }
        return try await base.archiveDetail(id: id)
    }
    func save(name: String, requestID: String, expectedConversationID: String) async throws -> AskSaveReceipt {
        if let saveHandler { return await saveHandler() }
        if let saveFailure { throw saveFailure }
        if let saveOverride { return saveOverride }
        return try await base.save(name: name, requestID: requestID, expectedConversationID: expectedConversationID)
    }
    func clear(requestID: String, expectedConversationID: String) async throws -> AskClearReceipt { try await base.clear(requestID: requestID, expectedConversationID: expectedConversationID) }
    func archive(name: String, requestID: String, expectedConversationID: String) async throws -> AskSaveReceipt { try await base.archive(name: name, requestID: requestID, expectedConversationID: expectedConversationID) }
    func restore(snapshotID: String, requestID: String, expectedConversationID: String) async throws -> AskRestoreReceipt { try await base.restore(snapshotID: snapshotID, requestID: requestID, expectedConversationID: expectedConversationID) }
}
