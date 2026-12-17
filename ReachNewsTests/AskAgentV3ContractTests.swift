import XCTest
@testable import ReachNews

/// Original fixed synthetic fixtures, not production observations or model calls.
/// Wire/DTO checks below are not a native Draft 2020-12 metaschema certification.
final class AskAgentV3ContractTests: XCTestCase {
    private typealias Object = [String: Any]
    private let expectedCases = [
        "save_continues", "clear_without_save", "archive_saves_and_clears",
        "restore_saves_current_then_copies", "busy_never_implicitly_cancels",
        "source_restricted_profile_and_clear", "state_sequence_and_two_bubbles",
        "personal_prompt_owner_version_conflict", "snapshot_string_cursor_and_safe_detail",
        "brief_alias_uses_main_agent"
    ]
    private func resource(_ name: String) throws -> Data {
        let bundle = Bundle(for: Self.self)
        for directory in ["AskAgentV3", "Fixtures/AskAgentV3", nil] as [String?] {
            if let url = bundle.url(forResource: name, withExtension: "json", subdirectory: directory) {
                return try Data(contentsOf: url)
            }
        }
        if let url = bundle.urls(forResourcesWithExtension: "json", subdirectory: nil)?
            .first(where: { $0.lastPathComponent == name + ".json" }) {
            return try Data(contentsOf: url)
        }
        throw NSError(domain: "AskAgentV3ContractTests", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Missing original v3 synthetic resource: \(name)"])
    }
    private func object(_ value: Any) throws -> Object { try XCTUnwrap(value as? Object) }
    private func data(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed])
    }
    private func cases() throws -> [Object] {
        try XCTUnwrap(object(JSONSerialization.jsonObject(with: resource("ask-agent-v3")))["cases"] as? [Object])
    }
    private func steps(_ caseID: String? = nil) throws -> [Object] {
        try cases().filter { caseID == nil || $0["id"] as? String == caseID }
            .flatMap { $0["steps"] as? [Object] ?? [] }
    }
    private func response(_ type: String, caseID: String? = nil) throws -> Object {
        try object(XCTUnwrap(steps(caseID).first { $0["responseType"] as? String == type }?["response"]))
    }
    private func validate(_ value: Any, _ kind: String) throws {
        try AskV3Wire.validate(data(value), kind: kind)
    }
    private func decode<T: Decodable>(_ value: Any, _ type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: data(value))
    }

    func testOriginalBundleInventoryAndLocalSchemaReferenceClosure() throws {
        let bundle = try object(JSONSerialization.jsonObject(with: resource("ask-agent-v3")))
        XCTAssertEqual(bundle["fixtureVersion"] as? Int, 1)
        XCTAssertEqual(bundle["protocolVersion"] as? Int, 3)
        let provenance = try object(XCTUnwrap(bundle["provenance"]))
        XCTAssertEqual(provenance["kind"] as? String, "normative-synthetic")
        XCTAssertEqual(provenance["productionObserved"] as? Bool, false)
        XCTAssertEqual(provenance["realModelCalls"] as? Bool, false)
        XCTAssertEqual(try cases().compactMap { $0["id"] as? String }, expectedCases)
        XCTAssertEqual(try cases().map { ($0["steps"] as? [Object])?.count ?? 0 }, [2, 1, 1, 1, 7, 8, 2, 4, 3, 2])
        let schema = try object(JSONSerialization.jsonObject(with: resource("ask-agent-v3.schema")))
        XCTAssertEqual(schema["$schema"] as? String, "https://json-schema.org/draft/2020-12/schema")
        let definitions = try object(XCTUnwrap(schema["$defs"]))
        XCTAssertEqual(definitions.count, 71)
        var referenceCount = 0
        func visit(_ value: Any) {
            if let object = value as? Object {
                if let reference = object["$ref"] as? String {
                    XCTAssertTrue(reference.hasPrefix("#/$defs/"))
                    XCTAssertNotNil(definitions[String(reference.dropFirst("#/$defs/".count))])
                    referenceCount += 1
                }
                object.values.forEach(visit)
            } else if let array = value as? [Any] { array.forEach(visit) }
        }
        visit(schema)
        // Includes the root FixtureBundle reference as in the original contract inventory.
        XCTAssertEqual(referenceCount, 153)
        try validate(bundle, "FixtureBundle")
    }

    func testAllThirtyOneResponsesAndFifteenBodiesAndSixQueries() throws {
        var inventory: [String: Int] = [:]
        var bodyInventory: [String: Int] = [:]
        var queryInventory: [String: Int] = [:]
        for step in try steps() {
            let type = try XCTUnwrap(step["responseType"] as? String)
            let value = try object(XCTUnwrap(step["response"]))
            try validate(value, type)
            switch type {
            case "AgentBootstrap": _ = try decode(value, AskAgentBootstrap.self)
            case "Agent": _ = try decode(value, AskAgent.self)
            case "AgentMessageReceipt": _ = try decode(value, AskAgentMessageReceipt.self)
            case "AgentState": _ = try decode(value, AskAgentState.self)
            case "AgentEventPage": _ = try decode(value, AskAgentEventPage.self)
            case "SnapshotList": _ = try decode(value, AskContextArchiveList.self)
            case "SnapshotDetail": _ = try decode(value, AskContextArchiveDetail.self)
            case "SaveReceipt": _ = try decode(value, AskSaveReceipt.self)
            case "ClearReceipt": _ = try decode(value, AskClearReceipt.self)
            case "RestoreReceipt": _ = try decode(value, AskRestoreReceipt.self)
            case "ContextSnapshot", "BriefContextSnapshot": _ = try decode(value, AskContextSnapshot.self)
            case "BriefMessageReceipt":
                _ = try decode(value, AskAcceptedMessage.self)
                _ = try decode(XCTUnwrap(value["agent"]), AskAgent.self)
                XCTAssertNil(value["state"])
            case "Execution": _ = try decode(value, AskExecution.self)
            case "ErrorResponse":
                XCTAssertFalse(try object(XCTUnwrap(value["error"]))["code"] as? String == nil)
            default: XCTFail("Uncovered fixture response \(type)")
            }
            inventory[type, default: 0] += 1
            let path = try XCTUnwrap(step["path"] as? String)
            if let body = step["body"] {
                let request: String
                if step["method"] as? String == "PATCH" { request = "PersonalPromptRequest" }
                else if path.hasSuffix("/clear") || path.hasSuffix("/restore") { request = "ContextRequest" }
                else if path.hasSuffix("/snapshots") || path.hasSuffix("/archive") { request = "SaveRequest" }
                else { request = "MessageRequest" }
                try validate(body, request)
                bodyInventory[request, default: 0] += 1
            }
            if let query = step["query"] {
                let request = path.hasSuffix("/snapshots") ? "SnapshotListQuery"
                    : path == "/api/v1/ask/events" ? "AgentEventQuery" : "ContextQuery"
                try validate(query, request)
                queryInventory[request, default: 0] += 1
            }
        }
        XCTAssertEqual(inventory, ["SaveReceipt": 2, "AgentMessageReceipt": 1, "ClearReceipt": 2,
                                  "RestoreReceipt": 1, "AgentState": 3, "ErrorResponse": 9,
                                  "Agent": 3, "AgentBootstrap": 1, "SnapshotList": 3,
                                  "AgentEventPage": 1, "ContextSnapshot": 2, "SnapshotDetail": 1,
                                  "BriefContextSnapshot": 1, "BriefMessageReceipt": 1])
        XCTAssertEqual(inventory.values.reduce(0, +), 31)
        XCTAssertEqual(bodyInventory.values.reduce(0, +), 15)
        XCTAssertEqual(Set(bodyInventory.keys), ["PersonalPromptRequest", "ContextRequest", "SaveRequest", "MessageRequest"])
        XCTAssertEqual(queryInventory, ["SnapshotListQuery": 2, "AgentEventQuery": 1, "ContextQuery": 3])
    }

    func testBootstrapRootAndContextCapabilitiesAreNotInterchangeable() throws {
        let original = try response("AgentBootstrap")
        try validate(original, "bootstrap") // Explicit null context is required and valid.
        let restricted = try decode(original, AskAgentBootstrap.self)
        XCTAssertTrue(restricted.supported)
        XCTAssertNil(restricted.context)
        XCTAssertEqual(restricted.agent.contextStatus, "restricted")
        XCTAssertNil(restricted.state.conversationId)
        var absent = original; absent.removeValue(forKey: "context")
        XCTAssertThrowsError(try validate(absent, "bootstrap"))
        var context = try response("ContextSnapshot")
        context.removeValue(forKey: "state")
        var available = original
        available["context"] = context
        try validate(available, "bootstrap")
        XCTAssertNotNil(try decode(available, AskAgentBootstrap.self).context)
        for key in ["persistentAgent", "contextSnapshots", "messageSegments", "approvalContinuation", "askPromptEditable", "personalPrompt"] {
            var caps = try object(XCTUnwrap(original["capabilities"]))
            caps.removeValue(forKey: key)
            var changed = original; changed["capabilities"] = caps
            XCTAssertThrowsError(try validate(changed, "bootstrap"), key)
            caps[key] = false; changed["capabilities"] = caps
            XCTAssertThrowsError(try validate(changed, "bootstrap"), key)
        }
        var caps = try object(XCTUnwrap(context["capabilities"]))
        caps["personalPrompt"] = true; context["capabilities"] = caps
        available["context"] = context
        XCTAssertThrowsError(try validate(available, "bootstrap"), "context has five capabilities, not six")
        var old = original; old["protocolVersion"] = 2
        XCTAssertThrowsError(try validate(old, "bootstrap"))
        XCTAssertThrowsError(try validate([:], "unknown-kind"))
    }

    func testRequiredNullableFieldsCannotBeSilentlyOmitted() throws {
        let baseline = try response("ContextSnapshot")
        for (list, keys) in [
            ("messages", ["executionId", "proposalId", "decision", "segmentSeq", "isFinal"]),
            ("executions", ["cancelRequestedAt", "leaseUntil", "error", "waitingRequestId", "resumeReason", "contextGeneration", "sourceBriefId"])
        ] {
            for key in keys {
                var changed = baseline
                var entities = try XCTUnwrap(baseline[list] as? [Object])
                entities[0].removeValue(forKey: key); changed[list] = entities
                XCTAssertThrowsError(try validate(changed, "contextSnapshot"), "Missing \(list).\(key)")
            }
        }
        let state = try response("AgentState")
        for key in ["conversationId", "activeExecutionId", "waitingRequestId", "runningActivity"] {
            var changed = state; changed.removeValue(forKey: key)
            XCTAssertThrowsError(try validate(changed, "state"), key)
            changed[key] = NSNull()
            XCTAssertNoThrow(try validate(changed, "state"), "Explicit null \(key)")
        }
        var conversation = try object(XCTUnwrap(baseline["conversation"]))
        conversation.removeValue(forKey: "briefId")
        var changed = baseline; changed["conversation"] = conversation
        XCTAssertThrowsError(try validate(changed, "contextSnapshot"))
        var restore = try response("RestoreReceipt")
        restore["safetySnapshotId"] = NSNull()
        try validate(restore, "restore")
        XCTAssertNil(try decode(restore, AskRestoreReceipt.self).safetySnapshotId)
        restore.removeValue(forKey: "safetySnapshotId")
        XCTAssertThrowsError(try validate(restore, "restore"))
        var list = try response("SnapshotList"); list.removeValue(forKey: "nextCursor")
        XCTAssertThrowsError(try validate(list, "archives"))
    }

    func testMessageSegmentsAreNumericAndEveryNestedMessageIsValidated() throws {
        let baseline = try response("ContextSnapshot", caseID: "state_sequence_and_two_bubbles")
        let snapshot = try decode(baseline, AskSnapshot.self)
        let assistant = snapshot.messages.filter { $0.role == "assistant" }
        XCTAssertEqual(assistant.count, 2)
        XCTAssertNotEqual(assistant[0].id, assistant[1].id)
        XCTAssertEqual(assistant.map(\.segmentSeq), [1, 2])
        XCTAssertEqual(assistant.map(\.isFinal), [0, 1])
        XCTAssertTrue(assistant[0].text.contains("\n"))
        XCTAssertEqual(assistant[0].executionId, assistant[1].executionId)
        for invalid in [true, false, 2, "1", -1, 0.5] as [Any] {
            var changed = baseline
            var messages = try XCTUnwrap(baseline["messages"] as? [Object])
            messages[1]["isFinal"] = invalid; changed["messages"] = messages
            XCTAssertThrowsError(try validate(changed, "contextSnapshot"), "isFinal \(invalid)")
        }
        var changed = baseline
        var events = try XCTUnwrap(baseline["events"] as? [Object])
        var payload = try object(XCTUnwrap(events[0]["payload"]))
        var message = try object(XCTUnwrap(payload["message"]))
        message["isFinal"] = true; payload["message"] = message
        events[0]["payload"] = payload; changed["events"] = events
        XCTAssertThrowsError(try validate(changed, "contextSnapshot"), "event payload cannot bypass the wire gate")
    }

    func testStateHasNoFabricatedTimestampAndUsesIndependentEventCursor() throws {
        let pageObject = try response("AgentEventPage")
        let page = try decode(pageObject, AskAgentEventPage.self)
        XCTAssertEqual(page.events.map(\.id), [301, 302, 303, 304, 305])
        XCTAssertEqual(page.events.map { $0.payload.revision }, [1, 2, 3, 4, 5])
        XCTAssertEqual(page.events.map { $0.payload.phase }, ["queued", "running", "tool_running", "running", "idle"])
        XCTAssertEqual(page.events[2].payload.runningActivity?.toolName, "read_file")
        let context = try decode(response("ContextSnapshot"), AskSnapshot.self)
        XCTAssertEqual(context.nextEventId, 43)
        XCTAssertEqual(context.nextMessageSeq, 3)
        XCTAssertEqual(page.nextEventId, 305)
        XCTAssertNotEqual(page.nextEventId, context.nextEventId)
        let state = try response("AgentState")
        for key in ["timestamp", "updatedAt", "workerToken", "checkpointJson", "personalPrompt"] {
            var changed = state; changed[key] = "not-public"
            XCTAssertThrowsError(try validate(changed, "state"), key)
        }
        for invalid in [true, 0, -1, 1.5, 9_007_199_254_740_992.0] as [Any] {
            var changed = state; changed["revision"] = invalid
            XCTAssertThrowsError(try validate(changed, "state"))
        }
        var errored = state; errored["phase"] = "error"; errored["lastError"] = "interrupted"
        try validate(errored, "state")
        errored["phase"] = "idle"
        XCTAssertThrowsError(try validate(errored, "state"))
        var event = try XCTUnwrap((pageObject["events"] as? [Object])?.first)
        event["conversationId"] = "not-an-agent-event-field"
        XCTAssertThrowsError(try validate(event, "statusEvent"))
    }

    func testSnapshotCursorIsOpaqueAndDetailIsSafeReadOnlyProjection() throws {
        let listSteps = try steps("snapshot_string_cursor_and_safe_detail")
        let first = try decode(XCTUnwrap(listSteps[0]["response"]), AskContextArchiveList.self)
        let next = try XCTUnwrap(first.nextCursor)
        XCTAssertTrue(first.hasMore)
        XCTAssertEqual(next, first.items.last?.id)
        XCTAssertEqual(try object(XCTUnwrap(listSteps[1]["query"]))["after"] as? String, next)
        let last = try decode(XCTUnwrap(listSteps[1]["response"]), AskContextArchiveList.self)
        XCTAssertFalse(last.hasMore); XCTAssertNil(last.nextCursor)
        var invalid = try object(XCTUnwrap(listSteps[0]["response"]))
        invalid["nextCursor"] = 1
        XCTAssertThrowsError(try validate(invalid, "archives"))
        XCTAssertThrowsError(try validate(["after": 1, "limit": 1], "SnapshotListQuery"))
        let original = try response("SnapshotDetail")
        let detail = try decode(original, AskContextArchiveDetail.self)
        XCTAssertTrue(detail.readOnly)
        XCTAssertEqual(detail.files.first?.path, "note.txt")
        XCTAssertEqual(detail.messages.first?.text, detail.transcript.first?.content.first?.text)
        XCTAssertEqual(detail.eventHighWater, 12)
        for key in ["workspaceRoot", "snapshotRoot", "rawContext", "checkpoint", "personalPrompt"] {
            var changed = original; changed[key] = "private"
            XCTAssertThrowsError(try validate(changed, "archiveDetail"))
        }
        for path in ["/etc/passwd", "../note.txt", "a/../note.txt", "file:///tmp/note.txt", "C:\\private\\note.txt"] {
            var changed = original
            var files = try XCTUnwrap(original["files"] as? [Object])
            files[0]["path"] = path; changed["files"] = files
            XCTAssertThrowsError(try validate(changed, "archiveDetail"), path)
        }
        var changed = original
        changed["transcript"] = [["role": "assistant", "content": [["type": "toolCall", "text": "not-public"]]]]
        XCTAssertThrowsError(try validate(changed, "archiveDetail"))
        changed = original; changed["readOnly"] = false
        XCTAssertThrowsError(try validate(changed, "archiveDetail"))
        var saved = try XCTUnwrap((original["messages"] as? [Object])?.first)
        saved["executionId"] = "must-not-revive"
        changed = original; changed["messages"] = [saved]
        XCTAssertThrowsError(try validate(changed, "archiveDetail"))
    }

    func testContextOperationsKeepDistinctSemanticsAndRestrictedClear() throws {
        let save = try decode(response("SaveReceipt", caseID: "save_continues"), AskSaveReceipt.self)
        let message = try decode(response("AgentMessageReceipt"), AskAgentMessageReceipt.self)
        XCTAssertEqual(save.conversation.id, message.conversation.id)
        XCTAssertEqual(save.agent.contextGeneration, message.agent.contextGeneration)
        let clear = try decode(response("ClearReceipt", caseID: "clear_without_save"), AskClearReceipt.self)
        XCTAssertNotEqual(save.conversation.id, clear.conversation.id)
        XCTAssertEqual(save.agent.id, clear.agent.id)
        XCTAssertEqual(save.agent.userPrompt, clear.agent.userPrompt)
        XCTAssertEqual(clear.agent.contextGeneration, save.agent.contextGeneration + 1)
        let archive = try decode(response("SaveReceipt", caseID: "archive_saves_and_clears"), AskSaveReceipt.self)
        XCTAssertEqual(archive.snapshot.id, save.snapshot.id)
        XCTAssertNotEqual(archive.conversation.id, save.conversation.id)
        let restore = try decode(response("RestoreReceipt"), AskRestoreReceipt.self)
        XCTAssertNotNil(restore.safetySnapshotId)
        XCTAssertNotEqual(restore.conversation.id, save.conversation.id)
        XCTAssertEqual(restore.agent.userPrompt, save.agent.userPrompt)
        let restrictedClear = try decode(response("ClearReceipt", caseID: "source_restricted_profile_and_clear"), AskClearReceipt.self)
        XCTAssertEqual(restrictedClear.agent.contextStatus, "available")
        XCTAssertEqual(restrictedClear.agent.id, save.agent.id)
        let busySteps = try steps("busy_never_implicitly_cancels")
        XCTAssertEqual(busySteps.filter { $0["status"] as? Int == 409 }.count, 4)
        for step in busySteps where step["status"] as? Int == 409 {
            let body = try object(XCTUnwrap(step["response"]))
            XCTAssertEqual(try object(XCTUnwrap(body["error"]))["code"] as? String, "context_busy")
        }
    }

    func testPersonalPromptFreezeAndBriefAliasAreNotNewAgents() throws {
        let current = try decode(response("Agent", caseID: "personal_prompt_owner_version_conflict"), AskAgent.self)
        let frozen = try decode(response("ContextSnapshot", caseID: "personal_prompt_owner_version_conflict"), AskSnapshot.self)
        XCTAssertEqual(current.promptVersion, 2)
        XCTAssertEqual(frozen.executions.first?.personalPromptVersion, 1)
        XCTAssertEqual(frozen.executions.first?.status, "queued")
        let alias = try response("BriefMessageReceipt")
        let main = try decode(response("AgentMessageReceipt"), AskAgentMessageReceipt.self)
        XCTAssertEqual(try decode(XCTUnwrap(alias["agent"]), AskAgent.self).id, main.agent.id)
        XCTAssertEqual(try decode(XCTUnwrap(alias["execution"]), AskExecution.self).sourceBriefId, "brief_demo_source")
        XCTAssertNil(alias["state"])
        var leaked = alias; leaked["state"] = try response("AgentState")
        XCTAssertThrowsError(try validate(leaked, "BriefMessageReceipt"))
        var privateExecution = try object(XCTUnwrap(alias["execution"]))
        privateExecution["personalPrompt"] = "frozen-private-copy"
        leaked = alias; leaked["execution"] = privateExecution
        XCTAssertThrowsError(try validate(leaked, "BriefMessageReceipt"))
    }

    func testRequestShapesRejectAuthorityActionAndWrongCursorTypes() throws {
        for kind in ["ContextRequest", "SaveRequest"] {
            let original: Object = ["requestId": "stable-id", "expectedConversationId": "aconv_demo_current"]
            try validate(original, kind)
            for extra in ["action", "userId", "agentId", "snapshotId"] {
                var changed = original; changed[extra] = "forged"
                XCTAssertThrowsError(try validate(changed, kind), "\(kind).\(extra)")
            }
            var missing = original; missing.removeValue(forKey: "expectedConversationId")
            XCTAssertThrowsError(try validate(missing, kind))
        }
        XCTAssertThrowsError(try validate(["expectedConversationId": "ctx", "name": "not-allowed"], "ContextRequest"))
        XCTAssertThrowsError(try validate(["prompt": "x", "expectedVersion": true], "PersonalPromptRequest"))
        XCTAssertThrowsError(try validate(["prompt": "x", "expectedVersion": 0], "PersonalPromptRequest"))
        XCTAssertThrowsError(try validate(["prompt": "x", "expectedVersion": 1, "userId": "other"], "PersonalPromptRequest"))
        XCTAssertNoThrow(try validate(["prompt": "", "expectedVersion": 1], "PersonalPromptRequest"))
        XCTAssertThrowsError(try validate(["message": "x", "sourceBriefId": 5], "MessageRequest"))
        XCTAssertThrowsError(try validate(["message": "x", "requestId": String(repeating: "x", count: 129)], "MessageRequest"))
        XCTAssertThrowsError(try validate(["message": String(repeating: "x", count: 20001)], "MessageRequest"))
        XCTAssertThrowsError(try validate(["after": "305"], "AgentEventQuery"))
        XCTAssertThrowsError(try validate(["messageAfter": true], "ContextQuery"))
    }

    func testSafeMinimalReceiptStillUsesV2ProjectionAndNullableArtifactsDecode() throws {
        let minimal: Object = ["id": "proposal", "conversationId": "ctx", "executionId": "exec",
                               "status": "invalidated", "decision": NSNull(), "actionStatus": "skipped",
                               "version": 1, "appliedAt": NSNull(), "result": NSNull()]
        try validate(minimal, "minimal")
        let receipt = try decode(minimal, AskMinimalReceipt.self)
        XCTAssertFalse(receipt.succeeded)
        for key in ["payload", "preview", "toolCallId", "messages", "workerToken", "hostPath"] {
            var leaked = minimal; leaked[key] = "not-public"
            XCTAssertThrowsError(try validate(leaked, "minimal"), key)
        }
        let artifact: Object = ["id": "restored-file", "conversationId": "ctx", "executionId": NSNull(),
                                "name": "note.txt", "mime": "text/plain", "bytes": 5,
                                "createdAt": "2026-12-04T06:00:00.000Z"]
        try validate(artifact, "Artifact")
        XCTAssertNil(try decode(artifact, AskArtifact.self).executionId)
        var missing = artifact; missing.removeValue(forKey: "executionId")
        XCTAssertThrowsError(try validate(missing, "Artifact"))
    }
}
