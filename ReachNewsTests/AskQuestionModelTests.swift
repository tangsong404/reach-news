import XCTest
@testable import ReachNews

/// The question-card mapping reproduces AskInlineProposal's decisions
/// exactly. These tests lock the mapping so a redesign cannot silently
/// relax a "can decide" condition.
final class AskQuestionModelTests: XCTestCase {

    private func proposal(
        status: String = "pending",
        actionStatus: String? = "not_started",
        operation: String = "channel.create",
        version: Int? = 1,
        toolCallId: String? = "call-1",
        summary: String? = "创建一个停用的测试频道，可以吗？",
        expiresAt: String = "2099-01-01T00:00:00Z",
        decision: String? = nil,
        businessResult: AskValue? = nil,
        effects: [String]? = ["仅自己可见，当前保持停用"]
    ) -> AskProposal {
        AskProposal(id: "p1", conversationId: "c1", executionId: "e1", operation: operation,
                    payload: .object(["channelId": .string("ch-1")]), status: status, result: businessResult,
                    preview: nil, expiresAt: expiresAt, createdAt: "2026-12-03T00:00:00Z", decidedAt: nil,
                    toolCallId: toolCallId, summary: summary, target: AskApprovalTarget(id: nil, name: "测试频道", kind: "channel"),
                    effects: effects, version: version, decision: decision, actionStatus: actionStatus)
    }

    private func make(
        _ proposal: AskProposal,
        supportsApprovalV2: Bool = true,
        canDecide: Bool = true,
        deciding: Bool = false,
        transientRunning: Bool = false,
        briefChannelID: String? = "ch-1"
    ) -> AskQuestionModel {
        AskQuestionModel.make(proposal: proposal, supportsApprovalV2: supportsApprovalV2,
                              canDecide: canDecide, deciding: deciding, transientRunning: transientRunning,
                              briefChannelID: briefChannelID, approveLabel: "同意", rejectLabel: "拒绝")
    }

    func testPendingProposalIsPendingWithBothOptions() {
        let model = make(proposal())
        XCTAssertEqual(model.phase(at: Date()), .pending)
        XCTAssertNil(model.statusKey(at: Date()))
        XCTAssertEqual(model.options.map(\.id), ["reject", "approve"])
        XCTAssertEqual(model.options[1].role, .primary)
        XCTAssertEqual(model.title, "创建一个停用的测试频道，可以吗？")
        XCTAssertEqual(model.details, ["仅自己可见，当前保持停用"])
        XCTAssertEqual(model.targetName, "测试频道")
    }

    func testDecidingProposalIsSubmitting() {
        let model = make(proposal(), deciding: true)
        XCTAssertEqual(model.phase(at: Date()), .submitting)
    }

    func testDeleteOperationMakesApproveDestructive() {
        let model = make(proposal(operation: "channel.delete"))
        XCTAssertEqual(model.options[1].role, .destructive)
        XCTAssertEqual(model.options[0].role, .secondary)
    }

    func testUnsubscribeOperationUsesPrimaryAccentNotRed() {
        // Unsubscribing is routine, not destructive: only .delete gets red.
        let model = make(proposal(operation: "channel.unsubscribe"))
        XCTAssertEqual(model.options[1].role, .primary)
    }

    func testLosesAccessWhenUnsubscribingTheCurrentBriefChannel() {
        let model = make(proposal(operation: "channel.unsubscribe"))
        XCTAssertTrue(model.losesAccess)
        let other = make(proposal(operation: "channel.unsubscribe"), briefChannelID: "ch-other")
        XCTAssertFalse(other.losesAccess)
        let create = make(proposal(operation: "channel.create"))
        XCTAssertFalse(create.losesAccess)
    }

    func testUnsupportedServerShowsUnavailable() {
        let model = make(proposal(), supportsApprovalV2: false)
        XCTAssertEqual(model.phase(at: Date()), .unsupported)
        XCTAssertEqual(model.statusKey(at: Date()), "ask.v2.unavailable")
    }

    func testLegacyProposalWithoutV2IsUnsupported() {
        let model = make(proposal(version: nil, toolCallId: nil))
        XCTAssertEqual(model.phase(at: Date()), .unsupported)
    }

    func testTimeExpiredProposalIsExpired() {
        let model = make(proposal(expiresAt: "2020-01-01T00:00:00Z"))
        XCTAssertEqual(model.phase(at: Date()), .expired)
        XCTAssertEqual(model.statusKey(at: Date()), "ask.private.status.expired")
    }

    func testTransientRunningIsRecorded() {
        let model = make(proposal(), transientRunning: true)
        XCTAssertEqual(model.phase(at: Date()), .recorded)
        XCTAssertEqual(model.statusKey(at: Date()), "ask.private.status.running")
    }

    func testQueuedActionIsRecorded() {
        let model = make(proposal(status: "approved", actionStatus: "queued"))
        XCTAssertEqual(model.phase(at: Date()), .recorded)
        XCTAssertEqual(model.statusKey(at: Date()), "ask.v2.decisionRecorded")
    }

    func testSkippedActionIsSkipped() {
        let model = make(proposal(status: "rejected", actionStatus: "skipped", decision: "reject"))
        XCTAssertEqual(model.phase(at: Date()), .skipped)
        XCTAssertEqual(model.statusKey(at: Date()), "ask.v2.skipped")
    }

    func testFailedActionIsFailed() {
        let model = make(proposal(status: "approved", actionStatus: "failed"))
        XCTAssertEqual(model.phase(at: Date()), .failed)
        XCTAssertEqual(model.statusKey(at: Date()), "ask.private.status.failed")
    }

    func testCanDecideFalseKeepsButtonsDisabled() {
        let model = make(proposal(), canDecide: false)
        XCTAssertEqual(model.phase(at: Date()), .pending)
        XCTAssertFalse(model.canDecide)
    }

    func testBusinessSucceededIsSucceeded() {
        let result = AskValue.object([
            "decision": .string("approve"), "status": .string("succeeded"),
            "result": .object(["channelId": .string("ui-created")]),
        ])
        let model = make(proposal(status: "approved", actionStatus: "succeeded", decision: "approve", businessResult: result))
        XCTAssertEqual(model.phase(at: Date()), .succeeded)
        XCTAssertEqual(model.statusKey(at: Date()), "ask.private.businessCompleted")
    }

    func testEffectRowsWithBareNegativeValuesAreDropped() {
        // "订阅状态：否 / 订阅颜色：无" read as debug dumps; only the
        // meaningful row survives.
        let model = make(proposal(effects: ["订阅状态：否", "订阅颜色：无", "否", "仅自己可见，当前保持停用"]))
        XCTAssertEqual(model.details, ["仅自己可见，当前保持停用"])
    }

    func testEffectRowsWithEnglishBareNegativesAreDropped() {
        let model = make(proposal(effects: ["Subscription: no", "Color: none", "Visible only to you"]))
        XCTAssertEqual(model.details, ["Visible only to you"])
    }

    func testEffectRowsWithRealValuesAreKept() {
        let model = make(proposal(effects: ["订阅状态：是", "颜色：蓝色", "10:30 开始"]))
        XCTAssertEqual(model.details, ["订阅状态：是", "颜色：蓝色", "10:30 开始"])
    }
}
