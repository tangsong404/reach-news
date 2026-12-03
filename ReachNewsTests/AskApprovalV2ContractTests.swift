import XCTest
@testable import ReachNews

/// Source-aligned synthetic wire fixtures only. These tests never call a server or a model,
/// and are not a substitute for running a native JSON Schema Draft 2020-12 validator.
final class AskApprovalV2ContractTests: XCTestCase {
    private typealias Object = [String: Any]
    private let fixtureIDs = [
        "waiting", "approve_queued", "action_success_message_completed", "reject_skip",
        "expire", "stop", "revoke", "source_unsubscribe_access_lost", "same_request_reused",
        "idempotency_conflict", "version_conflict", "stop_decided_queued", "legacy_card_blocked"
    ]

    private func resource(_ name: String) throws -> Data {
        let bundle = Bundle(for: AskApprovalV2ContractTests.self)
        // XcodeGen may flatten a resource group or preserve its containing directory.
        let subdirectories: [String?] = ["AskApprovalV2", "Fixtures/AskApprovalV2", nil]
        for directory in subdirectories {
            if let url = bundle.url(forResource: name, withExtension: "json", subdirectory: directory) {
                return try Data(contentsOf: url)
            }
        }
        let filename = name + ".json"
        if let url = bundle.urls(forResourcesWithExtension: "json", subdirectory: nil)?
            .first(where: { $0.lastPathComponent == filename }) {
            return try Data(contentsOf: url)
        }
        throw NSError(domain: "AskApprovalV2ContractTests", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Missing bundled synthetic resource: \(filename)"])
    }

    private func object(_ data: Data) throws -> Object {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? Object)
    }
    private func data(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    }
    private func cases() throws -> [Object] {
        try XCTUnwrap(object(resource("ask-approval-v2"))["cases"] as? [Object])
    }
    private func fixture(_ id: String) throws -> Object {
        try XCTUnwrap(cases().first { $0["id"] as? String == id }, "Missing fixture case \(id)")
    }
    private func snapshot(_ id: String) throws -> AskSnapshot {
        let value = try XCTUnwrap(fixture(id)["snapshot"] as? Object)
        let bytes = try data(value)
        try AskV2Wire.validate(bytes, kind: "snapshot")
        return try JSONDecoder().decode(AskSnapshot.self, from: bytes)
    }
    private func decision(_ id: String) throws -> AskDecisionReceipt {
        let bytes = try data(XCTUnwrap(fixture(id)["decisionReceipt"] as? Object))
        try AskV2Wire.validate(bytes, kind: "decision")
        return try JSONDecoder().decode(AskDecisionReceipt.self, from: bytes)
    }
    private func minimal(_ id: String) throws -> AskMinimalReceipt {
        let bytes = try data(XCTUnwrap(fixture(id)["minimalReceipt"] as? Object))
        try AskV2Wire.validate(bytes, kind: "minimal")
        return try JSONDecoder().decode(AskMinimalReceipt.self, from: bytes)
    }

    func testBundledOriginalResourcesDescribeThirteenIndependentSyntheticCases() throws {
        let bundle = try object(resource("ask-approval-v2"))
        XCTAssertEqual(bundle["fixtureVersion"] as? Int, 1)
        XCTAssertEqual(bundle["protocolVersion"] as? Int, 2)
        let provenance = try XCTUnwrap(bundle["provenance"] as? Object)
        XCTAssertEqual(provenance["kind"] as? String, "normative-synthetic")
        XCTAssertEqual(provenance["productionObserved"] as? Bool, false)
        XCTAssertEqual(provenance["realModelCalls"] as? Bool, false)
        XCTAssertEqual(try cases().compactMap { $0["id"] as? String }, fixtureIDs)
        let schema = try object(resource("ask-approval-v2.schema"))
        XCTAssertEqual(schema["$schema"] as? String, "https://json-schema.org/draft/2020-12/schema")
        XCTAssertEqual((schema["$defs"] as? Object)?.count, 42)
        // Parsing and inventory checks only: do not claim this executed the Schema engine.
    }

    func testEveryFixtureEntityAndAllFiftyNineEventInstancesDecode() throws {
        var snapshots = 0
        var decisions = 0
        var receipts = 0
        var eventCount = 0
        for item in try cases() {
            let id = try XCTUnwrap(item["id"] as? String)
            if let value = item["snapshot"] as? Object {
                let bytes = try data(value)
                XCTAssertNoThrow(try AskV2Wire.validate(bytes, kind: "snapshot"), id)
                let decoded = try JSONDecoder().decode(AskSnapshot.self, from: bytes)
                XCTAssertTrue(decoded.supportsApprovalV2, id)
                snapshots += 1
                for event in value["events"] as? [Object] ?? [] {
                    try decodeEvent(event, caseID: id)
                    eventCount += 1
                }
            }
            if let value = item["decisionReceipt"] as? Object {
                let bytes = try data(value)
                XCTAssertNoThrow(try AskV2Wire.validate(bytes, kind: "decision"), id)
                _ = try JSONDecoder().decode(AskDecisionReceipt.self, from: bytes)
                decisions += 1
            }
            if let value = item["minimalReceipt"] as? Object {
                let bytes = try data(value)
                XCTAssertNoThrow(try AskV2Wire.validate(bytes, kind: "minimal"), id)
                _ = try JSONDecoder().decode(AskMinimalReceipt.self, from: bytes)
                receipts += 1
            }
            for event in item["events"] as? [Object] ?? [] {
                try decodeEvent(event, caseID: id)
                eventCount += 1
            }
            if let error = item["error"] {
                let decoded = try JSONDecoder().decode(AskValue.self, from: data(error))
                XCTAssertNotNil(decoded["error"]["code"].string, id)
            }
        }
        XCTAssertEqual(snapshots, 8)
        XCTAssertEqual(decisions, 3)
        XCTAssertEqual(receipts, 2)
        XCTAssertEqual(eventCount, 59)
    }

    private func decodeEvent(_ object: Object, caseID: String) throws {
        let event = try JSONDecoder().decode(AskEvent.self, from: data(object))
        XCTAssertGreaterThan(event.id, 0, caseID)
        XCTAssertFalse(event.conversationId.isEmpty, caseID)
        guard let payload = object["payload"] as? Object else { return XCTFail(caseID) }
        if let execution = payload["execution"] as? Object {
            _ = try JSONDecoder().decode(AskExecution.self, from: data(execution))
        }
        for key in ["message", "decisionMessage"] {
            if let message = payload[key] as? Object {
                _ = try JSONDecoder().decode(AskMessage.self, from: data(message))
            }
        }
        if let proposal = payload["proposal"] as? Object {
            if proposal["toolCallId"] != nil {
                _ = try JSONDecoder().decode(AskProposal.self, from: data(proposal))
            } else {
                let bytes = try data(proposal)
                try AskV2Wire.validate(bytes, kind: "minimal")
                _ = try JSONDecoder().decode(AskMinimalReceipt.self, from: bytes)
            }
        }
    }

    func testWaitingIsCancellableButNotWorkingAndHasNoFabricatedAssistantMessage() throws {
        let value = try snapshot("waiting")
        let execution = try XCTUnwrap(value.executions.first)
        XCTAssertEqual(execution.status, "waiting_approval")
        XCTAssertTrue(execution.active)
        XCTAssertFalse(execution.working)
        XCTAssertNotNil(execution.waitingRequestId)
        XCTAssertEqual(value.messages.count, 1)
        XCTAssertFalse(value.messages.contains { $0.role == "assistant" })
        let proposal = try XCTUnwrap(value.proposals.first)
        let now = try XCTUnwrap(JSONDate.parse("2026-12-03T01:05:00.000Z"))
        XCTAssertTrue(proposal.actionable(at: now))
        XCTAssertTrue(proposal.isV2)
        XCTAssertEqual(proposal.actionStatus, "not_started")
        XCTAssertEqual(proposal.effects?.count, 9)
        XCTAssertFalse(proposal.businessSucceeded)
    }

    func testApprovalReceiptRecordsDecisionButDoesNotMeanBusinessSucceeded() throws {
        let receipt = try decision("approve_queued")
        XCTAssertEqual(receipt.proposal.status, "approved")
        XCTAssertEqual(receipt.proposal.actionStatus, "queued")
        XCTAssertFalse(receipt.proposal.businessSucceeded)
        XCTAssertEqual(receipt.execution?.status, "queued")
        XCTAssertEqual(receipt.execution?.resumeReason, "approval_decision")
        let message = try XCTUnwrap(receipt.decisionMessage)
        XCTAssertEqual(message.kind, "approval_decision")
        XCTAssertEqual(message.role, "user")
        XCTAssertEqual(message.decision, "approve")
        XCTAssertEqual(message.text, "同意")
        XCTAssertEqual(message.proposalId, receipt.proposal.id)
        XCTAssertEqual(message.executionId, receipt.execution?.id)
        XCTAssertNotEqual(message.id, receipt.execution?.messageId,
                         "A trusted decision is not a new execution's original user request")
    }

    func testOnlyActualActionResultMeansSuccessAndWaitingIDMayRemainAtCompletion() throws {
        let value = try snapshot("action_success_message_completed")
        let proposal = try XCTUnwrap(value.proposals.first)
        let execution = try XCTUnwrap(value.executions.first)
        XCTAssertEqual(proposal.version, 3)
        XCTAssertEqual(proposal.actionStatus, "succeeded")
        XCTAssertTrue(proposal.businessSucceeded)
        XCTAssertEqual(proposal.v2Result?.result?.channelId, "channel_example_created_001")
        XCTAssertEqual(execution.status, "completed")
        XCTAssertNotNil(execution.waitingRequestId)
        XCTAssertFalse(execution.active)
        XCTAssertTrue(value.messages.contains { $0.role == "assistant" && $0.kind == "text" })
    }

    func testRejectedDecisionQueuesContinuationBeforeItBecomesSkipped() throws {
        let queued = try decision("reject_skip")
        XCTAssertEqual(queued.proposal.status, "rejected")
        XCTAssertEqual(queued.proposal.actionStatus, "queued")
        XCTAssertEqual(queued.decisionMessage?.decision, "reject")
        XCTAssertFalse(queued.proposal.businessSucceeded)
        let skipped = try XCTUnwrap(snapshot("reject_skip").proposals.first)
        XCTAssertEqual(skipped.actionStatus, "skipped")
        XCTAssertEqual(skipped.v2Result?.reason, "user_denied")
        XCTAssertNotNil(skipped.appliedAt)
        XCTAssertFalse(skipped.businessSucceeded)
    }

    func testExpiredStoppedAndStoppedAfterDecisionNeverBecomeSuccess() throws {
        let expired = try snapshot("expire")
        let expiry = try XCTUnwrap(expired.proposals.first)
        XCTAssertEqual(expiry.status, "expired")
        XCTAssertEqual(expiry.actionStatus, "skipped")
        XCTAssertEqual(expiry.v2Result?.reason, "proposal_expired")
        XCTAssertEqual(expired.executions.first?.resumeReason, "approval_expired")
        XCTAssertFalse(expired.messages.contains { $0.kind == "approval_decision" })
        XCTAssertFalse(expiry.businessSucceeded)
        let stopped = try snapshot("stop")
        XCTAssertEqual(stopped.executions.first?.status, "cancelled")
        XCTAssertEqual(stopped.proposals.first?.status, "invalidated")
        XCTAssertEqual(stopped.proposals.first?.v2Result?.reason, "execution_stopped")
        let approvedThenStopped = try XCTUnwrap(snapshot("stop_decided_queued").proposals.first)
        XCTAssertEqual(approvedThenStopped.status, "approved")
        XCTAssertEqual(approvedThenStopped.decision, "approve")
        XCTAssertEqual(approvedThenStopped.actionStatus, "skipped")
        XCTAssertNotNil(approvedThenStopped.appliedAt)
        XCTAssertFalse(approvedThenStopped.businessSucceeded)
    }

    func testFrozenReusedReceiptIsOlderThanCurrentSuccessAndNotANewDecision() throws {
        let frozen = try decision("same_request_reused")
        let original = try decision("approve_queued")
        let current = try XCTUnwrap(snapshot("action_success_message_completed").proposals.first)
        XCTAssertTrue(frozen.reused)
        XCTAssertEqual(frozen.proposal.version, 2)
        XCTAssertEqual(frozen.proposal.actionStatus, "queued")
        XCTAssertEqual(current.version, 3)
        XCTAssertEqual(current.actionStatus, "succeeded")
        XCTAssertEqual(frozen.decisionMessage?.id, original.decisionMessage?.id)
        XCTAssertFalse(frozen.proposal.businessSucceeded)
        XCTAssertTrue(current.businessSucceeded)
        // Store merge/reconciliation tests must additionally prove that this frozen DTO cannot
        // overwrite the current entity. These independent fixture cases are not one event chain.
    }

    func testMinimalReceiptsExposeOnlySafeResultAndDoNotRestorePrivateScope() throws {
        let revoked = try minimal("revoke")
        XCTAssertFalse(revoked.succeeded)
        XCTAssertEqual(revoked.result?.reason, "execution_stopped")
        XCTAssertEqual(revoked.result?.accessLost, false)
        let lost = try minimal("source_unsubscribe_access_lost")
        XCTAssertTrue(lost.succeeded)
        XCTAssertEqual(lost.result?.accessLost, true)
        XCTAssertEqual(lost.result?.result?.subscribed, false)
        XCTAssertEqual(lost.result?.result?.channelId, "channel_example_source_001")
        let value = try XCTUnwrap(fixture("source_unsubscribe_access_lost")["minimalReceipt"] as? Object)
        XCTAssertThrowsError(try JSONDecoder().decode(AskProposal.self, from: data(value)))
        let revokedEvent = try XCTUnwrap(fixture("revoke")["sseAccessRevoked"] as? Object)
        XCTAssertThrowsError(try JSONDecoder().decode(AskEvent.self, from: data(revokedEvent)))
    }

    func testRequiredNullableFieldsCannotBeOmittedFromSnapshot() throws {
        let baseline = try XCTUnwrap(fixture("waiting")["snapshot"] as? Object)
        let groups = [
            ("messages", ["executionId", "proposalId", "decision"]),
            ("executions", ["cancelRequestedAt", "leaseUntil", "error", "waitingRequestId", "resumeReason"]),
            ("proposals", ["toolCallId", "preview", "summary", "target", "decision", "result", "decidedAt", "appliedAt"])
        ]
        for (field, keys) in groups {
            for key in keys {
                var changed = baseline
                var entities = try XCTUnwrap(changed[field] as? [Object])
                entities[0].removeValue(forKey: key)
                changed[field] = entities
                XCTAssertThrowsError(try AskV2Wire.validate(data(changed), kind: "snapshot"), "Missing \(field).\(key)")
            }
        }
        XCTAssertNoThrow(try AskV2Wire.validate(data(baseline), kind: "snapshot"), "Explicit null is valid")
    }

    func testDecisionReceiptRequiredNullableKeysAreNotOptionalProperties() throws {
        let baseline = try XCTUnwrap(fixture("approve_queued")["decisionReceipt"] as? Object)
        var terminal = baseline
        terminal["execution"] = NSNull()
        terminal["decisionMessage"] = NSNull()
        terminal["code"] = "proposal_expired"
        XCTAssertNoThrow(try AskV2Wire.validate(data(terminal), kind: "decision"))
        let decoded = try JSONDecoder().decode(AskDecisionReceipt.self, from: data(terminal))
        XCTAssertNil(decoded.execution)
        XCTAssertNil(decoded.decisionMessage)
        XCTAssertEqual(decoded.code, "proposal_expired")
        for key in ["execution", "decisionMessage"] {
            var absent = terminal
            absent.removeValue(forKey: key)
            XCTAssertThrowsError(try AskV2Wire.validate(data(absent), kind: "decision"), key)
        }
    }

    func testMinimalRequiredNullableKeysAndPrivateFieldRejection() throws {
        let baseline = try XCTUnwrap(fixture("source_unsubscribe_access_lost")["minimalReceipt"] as? Object)
        for key in ["decision", "appliedAt", "result"] {
            var absent = baseline; absent.removeValue(forKey: key)
            XCTAssertThrowsError(try AskV2Wire.validate(data(absent), kind: "minimal"), key)
        }
        for privateKey in ["payload", "preview", "summary", "target", "effects", "warnings", "toolCallId", "brief", "messages", "path", "workerToken", "checkpoint"] {
            var leaked = baseline; leaked[privateKey] = "must-not-be-public"
            XCTAssertThrowsError(try AskV2Wire.validate(data(leaked), kind: "minimal"), privateKey)
        }
        for key in ["decision", "reason", "result", "accessLost"] {
            var changed = baseline
            var result = try XCTUnwrap(changed["result"] as? Object)
            result.removeValue(forKey: key); changed["result"] = result
            XCTAssertThrowsError(try AskV2Wire.validate(data(changed), kind: "minimal"), "MinimalResult.\(key)")
        }
        for forbiddenOutput in ["enabled", "reused", "sourceBriefId", "hostPath"] {
            var changed = baseline
            var result = try XCTUnwrap(changed["result"] as? Object)
            var output = try XCTUnwrap(result["result"] as? Object)
            output[forbiddenOutput] = "forbidden"; result["result"] = output; changed["result"] = result
            XCTAssertThrowsError(try AskV2Wire.validate(data(changed), kind: "minimal"), forbiddenOutput)
        }
    }

    func testV2ProtocolGateAndSafeIntegerVersionValidation() throws {
        let baseline = try XCTUnwrap(fixture("waiting")["snapshot"] as? Object)
        var old = baseline; old["protocolVersion"] = 1
        XCTAssertThrowsError(try AskV2Wire.validate(data(old), kind: "snapshot"))
        old = baseline; old["capabilities"] = ["approvalContinuation": false, "askPromptEditable": true]
        XCTAssertThrowsError(try AskV2Wire.validate(data(old), kind: "snapshot"))
        let proposal = try XCTUnwrap((baseline["proposals"] as? [Object])?.first)
        for invalidVersion in [0.0, -1.0, 1.5, 9_007_199_254_740_992.0] {
            var changed = baseline
            var invalid = proposal; invalid["version"] = invalidVersion
            changed["proposals"] = [invalid]
            XCTAssertThrowsError(try AskV2Wire.validate(data(changed), kind: "snapshot"), "Version \(invalidVersion)")
        }
    }

    func testLegacyCardAndConflictFixturesDoNotDescribeSuccessfulGrant() throws {
        for (id, status, code) in [
            ("legacy_card_blocked", 404, "not_found"),
            ("idempotency_conflict", 409, "request_id_conflict"),
            ("version_conflict", 409, "proposal_version_conflict")
        ] {
            let item = try fixture(id)
            XCTAssertEqual(item["httpStatus"] as? Int, status)
            let error = try JSONDecoder().decode(AskValue.self, from: data(XCTUnwrap(item["error"])))
            XCTAssertEqual(error["error"]["code"].string, code)
            XCTAssertNil(item["decisionReceipt"])
        }
        var value = try XCTUnwrap(snapshot("waiting").proposals.first)
        value.toolCallId = nil
        XCTAssertFalse(value.isV2, "A retained legacy card cannot grant a v2 authorization")
        value.status = "approved"
        value.result = .object(["channelId": .string("legacy-channel")])
        XCTAssertFalse(value.businessSucceeded, "A legacy bare output is not a v2 action success")
    }
}
