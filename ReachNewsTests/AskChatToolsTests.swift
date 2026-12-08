import XCTest
import SwiftUI
import Observation
@testable import ReachNews

@MainActor
final class AskChatToolsTests: XCTestCase {
    private struct Harness {
        let store: AskAgentStore
        let api: AskAgentAPIClient
        let transport: StubTransport
        let credentials: InMemoryCredentials
    }
    private func harness(unsupportedSave: Bool = false, failMessageOnce: Bool = false, change: @escaping (URLRequest, Data) throws -> Data = { _, data in data }) -> Harness {
        let fixture = AskAgentUITestFixture()
        var remainingMessageFailures = failMessageOnce ? 1 : 0
        let transport = StubTransport { request in
            if remainingMessageFailures > 0 && request.httpMethod == "POST" && request.url?.path == "/api/v1/ask/messages" {
                remainingMessageFailures -= 1
                throw URLError(.networkConnectionLost)
            }
            if unsupportedSave && request.httpMethod == "POST" && request.url?.path == "/api/v1/ask/snapshots" {
                return (405, Data("{\"error\":{\"code\":\"method_not_allowed\"}}".utf8))
            }
            let (data, response) = try fixture.response(request)
            return (response.statusCode, try change(request, data))
        }
        let credentials = InMemoryCredentials(token: "chat-tools-synthetic")
        let url = URL(string: "https://ui-fixture.invalid")!
        let api = AskAgentAPIClient(baseURL: url, credentials: credentials, transport: transport)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("chat-tools-\(UUID().uuidString)")
        return Harness(store: AskAgentStore(api: api, legacy: AskAPIClient(baseURL: url, credentials: credentials, transport: transport), stream: nil,
                                          journal: AskPendingJournal(directory: root.appendingPathComponent("journal")), operationDirectory: root.appendingPathComponent("operations")),
                       api: api, transport: transport, credentials: credentials)
    }
    nonisolated private static func message(_ index: Int, context: String, system: Bool = false) -> [String: Any] {
        ["id": "export-\(index)", "conversationId": context, "executionId": NSNull(), "seq": index,
         "role": system ? "system" : (index % 2 == 0 ? "assistant" : "user"),
         "text": system ? "SYSTEM_PRIVATE_SENTINEL" : "公开消息 \(index) 🐙", "status": "completed",
         "createdAt": "2026-12-05T00:00:00.000Z", "kind": "text", "proposalId": NSNull(), "decision": NSNull(),
         "segmentSeq": NSNull(), "isFinal": NSNull()]
    }

    func testHostedAgentPageLoadsItsInitialBaselineWithoutRelyingOnCallbackOrder() async throws {
        let h = harness(); defer { h.store.suspend() }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first(where: \.isKeyWindow)
        let window = UIWindow(windowScene: scene)
        window.frame = UIScreen.main.bounds
        let environment = UITestLaunchFixture.makeEnvironment()
        let controller = UIHostingController(rootView: AskAgentHomeView(agentStore: h.store, isRoot: true).environment(environment))
        window.rootViewController = controller
        defer { window.isHidden = true; window.rootViewController = nil; previous?.makeKeyAndVisible() }
        let ready = expectation(description: "hosted page requested and loaded its baseline")
        observeReady(h.store, expectation: ready)
        window.makeKeyAndVisible()
        controller.loadViewIfNeeded()
        controller.view.frame = window.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        await fulfillment(of: [ready], timeout: 30)
        XCTAssertNotNil(h.store.chat?.conversation, "Hosted state: loading=\(h.store.loading), available=\(h.store.available), error=\(h.store.errorKey ?? "none"), requests=\(h.transport.recorded.map { $0.method + " " + $0.url.path })")
        XCTAssertTrue(h.store.available)
        XCTAssertNil(h.store.errorKey)
        XCTAssertTrue(h.transport.recorded.contains { $0.method == "GET" && $0.url.path == "/api/v1/ask" })
    }
    private func observeReady(_ store: AskAgentStore, expectation: XCTestExpectation) {
        if store.chat?.conversation != nil { expectation.fulfill(); return }
        withObservationTracking { _ = store.chat?.conversation } onChange: {
            Task { @MainActor in self.observeReady(store, expectation: expectation) }
        }
    }

    func testQuotedSendUsesOnlyOrdinaryMessageTextAndClearsTheOriginalDraft() async throws {
        let h = harness(); defer { h.store.suspend() }
        await h.store.activate()
        let chat = try XCTUnwrap(h.store.chat)
        let reference = AskMessageQuote(conversationID: try XCTUnwrap(chat.conversation?.id), messageID: "visible-message", title: "引用可及：", text: "第一段 🐙\n第二段")
        chat.draft = "我的追问"
        await chat.send(sourceBriefID: nil, quoting: reference)
        let request = try XCTUnwrap(h.transport.recorded.first { $0.method == "POST" && $0.url.path == "/api/v1/ask/messages" })
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.body)) as? [String: Any])
        XCTAssertEqual(body["message"] as? String, reference.body(reply: "我的追问"))
        XCTAssertNil(body["replyToMessageId"])
        XCTAssertNil(body["composerDraft"])
        XCTAssertTrue(chat.draft.isEmpty)
        XCTAssertTrue(chat.pending.isEmpty)
    }
    func testQuotedUnknownSendBlocksExportAndExplicitRetryKeepsItsNonceAndFullBody() async throws {
        let h = harness(failMessageOnce: true); defer { h.store.suspend() }; await h.store.activate()
        let chat = try XCTUnwrap(h.store.chat)
        let quote = AskMessageQuote(conversationID: try XCTUnwrap(chat.conversation?.id), messageID: "quoted", title: "引用可及：", text: "原文 🐙")
        chat.draft = "不要丢失追问"
        await chat.send(sourceBriefID: nil, quoting: quote)
        let pending = try XCTUnwrap(chat.pending.first)
        XCTAssertEqual(pending.composerDraft, "不要丢失追问")
        do { _ = try await h.store.readCurrentRecord(); XCTFail("An unresolved intent cannot be silently omitted") }
        catch { XCTAssertEqual(error as? AskChatReadError, .pending) }
        await chat.send(sourceBriefID: nil, quoting: quote)
        let requests = h.transport.recorded.filter { $0.method == "POST" && $0.url.path == "/api/v1/ask/messages" }
        XCTAssertEqual(requests.count, 2)
        for request in requests {
            let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.body)) as? [String: Any])
            XCTAssertEqual(body["requestId"] as? String, pending.id)
            XCTAssertEqual(body["message"] as? String, quote.body(reply: "不要丢失追问"))
        }
        XCTAssertTrue(chat.pending.isEmpty)
        XCTAssertTrue(chat.draft.isEmpty)
    }
    func testOldContextQuoteAndOversizedQuoteKeepDraftAndNeverPost() async throws {
        let h = harness(); defer { h.store.suspend() }; await h.store.activate()
        let chat = try XCTUnwrap(h.store.chat)
        chat.draft = "保留草稿"
        await chat.send(sourceBriefID: nil, quoting: AskMessageQuote(conversationID: "old-context", messageID: "m", title: "引用", text: "旧内容"))
        XCTAssertEqual(chat.errorKey, "ask.quote.expired")
        let context = try XCTUnwrap(chat.conversation?.id)
        await chat.send(sourceBriefID: nil, quoting: AskMessageQuote(conversationID: context, messageID: "m", title: "引用", text: String(repeating: "x", count: 20_000)))
        XCTAssertEqual(chat.errorKey, "ask.message.tooLong")
        XCTAssertEqual(chat.draft, "保留草稿")
        XCTAssertFalse(h.transport.recorded.contains { $0.method == "POST" })
    }
    func testQuotedOutboxJournalAndLegacyDecodeRemainCompatible() throws {
        let pending = AskPendingMessage(id: "stable", text: "引用\n> source\n\nreply", sourceBriefId: "brief", expectedConversationId: "context", composerDraft: "reply")
        XCTAssertEqual(try JSONDecoder().decode(AskPendingMessage.self, from: JSONEncoder().encode(pending)), pending)
        let old = try JSONDecoder().decode(AskPendingMessage.self, from: Data("{\"id\":\"old\",\"text\":\"message\"}".utf8))
        XCTAssertNil(old.composerDraft)
        XCTAssertEqual(old.text, "message")
    }
    func testReaderLoadsMoreThanEightyMessagesAndNeverExportsSystemOrWrites() async throws {
        let h = harness { request, data in
            guard request.url?.path.contains("/ask/conversations/") == true else { return data }
            var value = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            let id = (value["conversation"] as! [String: Any])["id"] as! String
            let after = Int(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "messageAfter" }!.value!)!
            let end = min(after + 100, 251)
            value["messages"] = after < 251 ? ((after + 1)...end).map { Self.message($0, context: id, system: $0 == 251) } : []
            value["nextMessageSeq"] = end
            var more = value["hasMore"] as! [String: Bool]; more["messages"] = end < 251; value["hasMore"] = more
            return try JSONSerialization.data(withJSONObject: value)
        }
        let boot = try await h.api.bootstrap()
        let record = try await AskChatReader.read(api: h.api, agentID: boot.agent.id, userID: boot.agent.userId, conversationID: boot.agent.activeConversationId, validate: {})
        XCTAssertEqual(record.messages.count, 250)
        XCTAssertEqual(record.messages.first?.seq, 1)
        XCTAssertEqual(record.messages.last?.seq, 250)
        let text = try record.markdown(title: "Chat", userLabel: "我", assistantLabel: "可及")
        XCTAssertTrue(text.contains("公开消息 1 🐙"))
        XCTAssertTrue(text.contains("公开消息 250 🐙"))
        XCTAssertFalse(text.contains("SYSTEM_PRIVATE_SENTINEL"))
        XCTAssertEqual(h.transport.recorded.filter { $0.url.path.contains("/ask/conversations/") }.count, 3)
        XCTAssertTrue(h.transport.recorded.allSatisfy { $0.method == "GET" })
    }
    func testReaderRejectsStalledCursorRatherThanReturningPartialData() async throws {
        let h = harness { request, data in
            guard request.url?.path.contains("/ask/conversations/") == true else { return data }
            var value = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            value["messages"] = []; value["nextMessageSeq"] = 0
            var more = value["hasMore"] as! [String: Bool]; more["messages"] = true; value["hasMore"] = more
            return try JSONSerialization.data(withJSONObject: value)
        }
        let boot = try await h.api.bootstrap()
        do { _ = try await AskChatReader.read(api: h.api, agentID: boot.agent.id, userID: boot.agent.userId, conversationID: boot.agent.activeConversationId, validate: {}); XCTFail("Must reject an incomplete read") }
        catch { XCTAssertEqual(error as? AskChatReadError, .incomplete) }
    }
    func testReadScopeIsCheckedAfterEveryAwaitBeforePublishing() async throws {
        let h = harness(); let boot = try await h.api.bootstrap(); var checks = 0
        do {
            _ = try await AskChatReader.read(api: h.api, agentID: boot.agent.id, userID: boot.agent.userId, conversationID: boot.agent.activeConversationId) {
                checks += 1
                if checks == 2 { throw AskChatReadError.changed }
            }
            XCTFail("Late results cannot be published")
        } catch { XCTAssertEqual(error as? AskChatReadError, .changed) }
        XCTAssertEqual(checks, 2)
    }
    func testCurrentExportDoesNotIncludePersonalPromptOrMutateServer() async throws {
        let h = harness(); defer { h.store.suspend() }; await h.store.activate()
        try await h.store.updatePrompt("PRIVATE_PROMPT_SENTINEL", expectedVersion: try XCTUnwrap(h.store.agent?.promptVersion))
        let count = h.transport.recorded.count
        let record = try await h.store.readCurrentRecord()
        let text = try record.markdown(title: "Chat", userLabel: "User", assistantLabel: "Assistant")
        XCTAssertFalse(text.contains("PRIVATE_PROMPT_SENTINEL"))
        XCTAssertTrue(h.transport.recorded.dropFirst(count).allSatisfy { $0.method == "GET" })
    }
    func testConfirmationBoundToAnOldContextCannotClearTheNewOne() async throws {
        let h = harness(); defer { h.store.suspend() }; await h.store.activate()
        let old = try XCTUnwrap(h.store.agent?.activeConversationId)
        _ = try await h.api.clear(requestID: "other-device", expectedConversationID: old)
        await h.store.activate()
        let count = h.transport.recorded.filter { $0.method == "POST" }.count
        let accepted = await h.store.perform("clear", expectedConversationID: old)
        XCTAssertFalse(accepted)
        XCTAssertEqual(h.store.errorKey, "agent.contextChanged")
        XCTAssertEqual(h.transport.recorded.filter { $0.method == "POST" }.count, count)
    }
    func testMarkdownFileUsesOwnedUUIDDirectoryAndCleansOnlyItsFile() throws {
        let file = try AskMarkdownFile(text: "# Chat\n中文 🐙")
        XCTAssertEqual(file.url.pathExtension, "md")
        XCTAssertEqual(try String(contentsOf: file.url, encoding: .utf8), "# Chat\n中文 🐙")
        let directory = file.url.deletingLastPathComponent()
        XCTAssertEqual(directory.lastPathComponent, file.id.uuidString)
        file.remove()
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }
    func testMissingInterfaceIsDistinctFromBusyAndNetworkFailures() {
        XCTAssertEqual(askFeatureErrorKey(AskClientError.server("method_not_allowed")), "service.unsupported")
        XCTAssertEqual(askFeatureErrorKey(AskClientError.server("context_busy")), "agent.contextBusy")
        XCTAssertEqual(askFeatureErrorKey(AskClientError.transport), "error.offline")
    }
    private func archive(path: String = "notes.txt") -> AskContextArchiveDetail {
        let date = "2026-12-05T00:00:00.000Z"
        let visible = AskContextArchiveMessage(id: "visible", seq: 1, role: "assistant", text: "可见聊天 🐙", status: "completed", kind: "text", createdAt: date)
        let hidden = AskContextArchiveMessage(id: "system", seq: 2, role: "system", text: "SYSTEM_PRIVATE_SENTINEL", status: "completed", kind: "text", createdAt: date)
        let result = AskValue.object(["decision": .string("approve"), "status": .string("succeeded"),
                                      "result": .object(["channelId": .string("public-channel"), "grant": .string("RESULT_PRIVATE_SENTINEL")])])
        return AskContextArchiveDetail(id: "snapshot", name: "Archive", createdAt: date, available: true, status: "available", fileCount: 1, bytes: 12,
            readOnly: true, files: [AskContextArchiveFile(path: path, type: "file", bytes: 12, sha256: String(repeating: "a", count: 64))], version: 1,
            messages: [visible, hidden], activities: [AskContextArchiveActivity(toolName: "read_file", title: "Tool", status: "completed", args: ["secret": .string("ARGS_PRIVATE_SENTINEL")], result: ["secret": .string("ACTIVITY_PRIVATE_SENTINEL")], createdAt: date, finishedAt: date)],
            auditReceipts: [AskContextArchiveAuditReceipt(id: "audit", operation: "channel.create", summary: "创建频道", status: "approved", decision: "approve", actionStatus: "succeeded", result: result, createdAt: date, decidedAt: date, appliedAt: date, readOnly: true)],
            transcript: [AskContextArchiveTranscript(role: "toolResult", content: [AskContextArchiveText(type: "text", text: "TRANSCRIPT_PRIVATE_SENTINEL")])],
            origins: [AskContextArchiveOrigin(snapshotId: "public-origin", eventHighWater: 99999999)], eventHighWater: 99999999,
            artifacts: [AskContextArchiveArtifact(id: "file", path: path, name: "notes.txt", mime: "text/plain", bytes: 12, createdAt: date)])
    }
    func testArchiveMarkdownIncludesSafeRecordsButNeverRawActivitiesOrTranscript() throws {
        let record = try AskPublicChatRecord.archive(archive())
        let text = try record.markdown(title: "Archive", userLabel: "我", assistantLabel: "可及")
        XCTAssertEqual(record.messages.count, 1)
        XCTAssertEqual(text.components(separatedBy: "可见聊天 🐙").count - 1, 1)
        XCTAssertTrue(text.contains("public-channel"))
        XCTAssertTrue(text.contains("public-origin"))
        XCTAssertTrue(text.contains("notes.txt"))
        for secret in ["SYSTEM_PRIVATE_SENTINEL", "RESULT_PRIVATE_SENTINEL", "ARGS_PRIVATE_SENTINEL", "ACTIVITY_PRIVATE_SENTINEL", "TRANSCRIPT_PRIVATE_SENTINEL", "99999999"] { XCTAssertFalse(text.contains(secret), secret) }
    }
    func testArchiveRejectsAbsoluteOrTraversingReferencesRatherThanSharingHostPaths() {
        for path in ["/private/secret", "../../secret", "C:\\secret", "a/../secret"] {
            XCTAssertThrowsError(try AskPublicChatRecord.archive(archive(path: path)))
        }
    }
    func testIdentityChangeDuringReadCannotPublishOldOwnerData() async throws {
        var flip = false
        var credentials: InMemoryCredentials?
        let h = harness { request, data in
            if flip && request.url?.path.contains("/ask/conversations/") == true { try credentials?.store(token: "different-synthetic-identity") }
            return data
        }
        credentials = h.credentials
        defer { h.store.suspend() }
        await h.store.activate()
        flip = true
        do { _ = try await h.store.readCurrentRecord(); XCTFail("Must not publish old owner data") }
        catch { XCTAssertEqual(error as? AskChatReadError, .changed) }
        XCTAssertNil(h.store.agent)
        XCTAssertNil(h.store.chat)
    }
    func testKnownMissingSaveInterfaceDoesNotPoisonLaterClearWithAnUnknownOperation() async throws {
        let h = harness(unsupportedSave: true); defer { h.store.suspend() }; await h.store.activate()
        let old = try XCTUnwrap(h.store.agent?.activeConversationId)
        let saved = await h.store.perform("save", expectedConversationID: old)
        XCTAssertFalse(saved)
        XCTAssertEqual(h.store.errorKey, "service.unsupported")
        let cleared = await h.store.perform("clear", expectedConversationID: old)
        XCTAssertTrue(cleared)
        XCTAssertNotEqual(h.store.agent?.activeConversationId, old)
    }
    func testSnapshotExportUsesOnlyGetsAndNeverRestoresOrSavesToReadFiles() async throws {
        let h = harness(); defer { h.store.suspend() }; await h.store.activate()
        _ = await h.store.perform("save", name: "Snapshot")
        await h.store.loadArchives(reset: true)
        let snapshot = try XCTUnwrap(h.store.archives.first)
        let count = h.transport.recorded.count
        _ = try await h.store.readArchiveRecord(snapshot.id)
        XCTAssertTrue(h.transport.recorded.dropFirst(count).allSatisfy { $0.method == "GET" })
        XCTAssertFalse(h.transport.recorded.dropFirst(count).contains { $0.url.path.hasSuffix("/restore") || $0.url.path.contains("/files/") })
    }

}
