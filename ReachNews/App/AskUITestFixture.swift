#if DEBUG
import Foundation

/// Isolated v2 server simulator. Uses no Keychain, network, real model, or shared history.
final class AskUITestFixture: @unchecked Sendable {
    private let lock = NSLock()
    private let phase: String?
    /// Whether the snapshot advertises image attachments. Defaults to the
    /// UI_TEST_ASK_ATTACHMENTS launch environment; unit tests pass it
    /// directly because the test runner's environment cannot be changed
    /// from inside the process.
    private let attachmentsEnabled: Bool
    init(phase: String? = nil, attachments: Bool? = nil) {
        self.phase = phase
        self.attachmentsEnabled = attachments ?? (ProcessInfo.processInfo.environment["UI_TEST_ASK_ATTACHMENTS"] == "1")
    }
    private var messages: [[String: Any]] = []
    private var executions: [[String: Any]] = []
    private var decision: String?
    private var frozenReceipt: [String: Any]?
    private var pendingCompletion = false
    private var uploadedAttachments = 0
    private let conversation: [String: Any] = ["id": "ui-ask-conversation", "userId": "ui-fixture-user", "briefId": "ui-fixture-brief", "createdAt": "2026-12-03T00:00:00Z", "updatedAt": "2026-12-03T00:00:00Z"]

    func response(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        lock.lock(); defer { lock.unlock() }
        let path = request.url!.path
        let payload: Any
        var status = 200
        if path.hasSuffix("/ask") && request.httpMethod == "POST" {
            let body = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any] ?? [:]
            guard let key = body["requestId"] as? String, let text = body["message"] as? String else { throw URLError(.badServerResponse) }
            if let old = executions.first(where: { $0["requestId"] as? String == key }),
               let message = messages.first(where: { $0["id"] as? String == old["messageId"] as? String }) {
                payload = ["conversation": conversation, "message": message, "execution": old, "reused": true]
            } else {
                let n = executions.count + 1
                let id = "ui-execution-\(n)"
                let message = makeMessage(id: "ui-message-\(n)", execution: id, text: text, role: "user")
                // Only the first execution in the chat phase waits for the
                // approval decision; a follow-up send is a plain running
                // execution, so its status line (and stop button) appears.
                var execution: [String: Any] = ["id": id, "conversationId": conversation["id"]!, "messageId": message["id"]!, "requestId": key,
                                              "status": phase == "chat" && n == 1 ? "waiting_approval" : "running", "cancelRequestedAt": NSNull(), "leaseUntil": NSNull(), "error": NSNull(),
                                              "createdAt": "2026-12-03T00:00:00Z", "updatedAt": "2026-12-03T00:00:00Z",
                                              "waitingRequestId": NSNull(), "resumeReason": NSNull()]
                if phase == "chat" && n == 1 { execution["waitingRequestId"] = "ui-proposal" }
                messages.append(message)
                if phase != "waiting" && phase != "tool" && phase != "chat" {
                    messages.append(makeMessage(id: "ui-assistant-\(n)", execution: id, text: "这是本篇日报的私人测试回复。联网搜索尚未配置。", role: "assistant"))
                }
                executions.append(execution)
                payload = ["conversation": conversation, "message": message, "execution": execution, "reused": false]
            }
            status = 202
        } else if path.hasSuffix("/attachments") && request.httpMethod == "POST" {
            uploadedAttachments += 1
            payload = ["attachmentId": "ui-attachment-\(uploadedAttachments)"]
            status = 201
        } else if path.hasSuffix("/cancel") {
            let id = path.split(separator: "/").dropLast().last.map(String.init) ?? ""
            guard let index = executions.firstIndex(where: { $0["id"] as? String == id }) else { throw URLError(.badURL) }
            executions[index]["status"] = "cancelled"
            payload = executions[index]
        } else if path.hasSuffix("/decision") {
            let input = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any] ?? [:]
            guard let choice = input["decision"] as? String, ["approve", "reject"].contains(choice),
                  let requestID = input["requestId"] as? String, request.value(forHTTPHeaderField: "Idempotency-Key") == requestID,
                  input["expectedVersion"] as? Int != nil else { throw URLError(.badServerResponse) }
            if let frozenReceipt {
                var repeated = frozenReceipt; repeated["reused"] = true; payload = repeated
            } else {
                decision = choice
                let message = makeMessage(id: "ui-decision-1", execution: "ui-execution-1", text: choice == "approve" ? "同意" : "拒绝", role: "user", kind: "approval_decision", proposalID: "ui-proposal", choice: choice)
                messages.append(message)
                executions[0]["status"] = "queued"
                executions[0]["resumeReason"] = "approval_decision"
                pendingCompletion = true
                let receipt: [String: Any] = ["proposal": proposal, "execution": executions[0], "decisionMessage": message, "reused": false]
                frozenReceipt = receipt; payload = receipt
            }
            status = 202
        } else if path.hasSuffix("/receipt") {
            var minimal = proposal
            minimal = minimal.filter { ["id", "conversationId", "executionId", "status", "decision", "actionStatus", "version", "appliedAt", "result"].contains($0.key) }
            if var result = minimal["result"] as? [String: Any] {
                result["reason"] = decision == "reject" ? "user_denied" as Any : NSNull()
                result["accessLost"] = false
                minimal["result"] = result
            }
            payload = minimal
        } else if path.contains("/files/") {
            return (Data("<html>This is plain text, not executable HTML.</html>".utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/plain; charset=utf-8"])!)
        } else {
            if pendingCompletion {
                pendingCompletion = false
                executions[0]["status"] = "completed"
                executions[0]["updatedAt"] = "2026-12-03T00:00:03Z"
                let text = decision == "approve" ? "已创建测试频道，当前保持停用。\n\n这是第二段回复，独立气泡展示。\n\n联网搜索尚未配置。" : "已跳过，不会创建该频道。"
                messages.append(makeMessage(id: "ui-assistant-1", execution: "ui-execution-1", text: text, role: "assistant"))
            }
            // In the default phase the canned assistant reply is the whole
            // answer: once it exists, a still-running execution is done, so
            // the status line clears and the composer slot returns to send
            // (mirrors production). Only a running execution completes:
            // a cancelled one must stay cancelled. The waiting/tool phases
            // stay running by design, and the chat phase stays
            // waiting_approval.
            if phase == nil, !executions.isEmpty,
               (executions[0]["status"] as? String) == "running",
               messages.contains(where: { ($0["role"] as? String) == "assistant" }) {
                executions[0]["status"] = "completed"
            }
            let activity: [String: Any] = ["id": "ui-activity", "conversationId": conversation["id"]!, "executionId": "ui-execution-1", "toolName": "get_brief", "title": "读取本篇日报", "status": phase == "tool" ? "running" : "completed", "args": [:], "createdAt": "2026-12-03T00:00:00Z", "finishedAt": NSNull(), "result": ["status": "completed"]]
            var capabilities: [String: Any] = ["approvalContinuation": true, "askPromptEditable": true]
            if attachmentsEnabled {
                capabilities["attachments"] = ["images": true, "maxCount": 4, "maxBytes": 5242880]
            }
            payload = ["protocolVersion": 2, "capabilities": capabilities,
                       "conversation": conversation, "messages": messages, "executions": executions,
                       "activities": executions.isEmpty ? [] : [activity], "proposals": executions.isEmpty ? [] : [proposal],
                       "artifacts": executions.isEmpty ? [] : [["id": "ui-artifact", "conversationId": conversation["id"]!, "executionId": "ui-execution-1", "name": "分析.txt", "mime": "text/plain", "bytes": 60, "createdAt": "2026-12-03T00:00:01Z"]],
                       "events": [], "nextEventId": 0, "nextMessageSeq": messages.count, "nextExecutionCursor": executions.count,
                       "nextActivityCursor": executions.isEmpty ? 0 : 1, "nextProposalCursor": executions.isEmpty ? 0 : 1, "nextArtifactCursor": executions.isEmpty ? 0 : 1,
                       "hasMore": ["messages": false, "events": false, "executions": false, "activities": false, "proposals": false, "artifacts": false]] as [String: Any]
        }
        return (try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!)
    }
    private func makeMessage(id: String, execution: String, text: String, role: String, kind: String = "text", proposalID: String? = nil, choice: String? = nil) -> [String: Any] {
        ["id": id, "conversationId": conversation["id"]!, "executionId": execution, "seq": messages.count + 1, "role": role, "text": text, "status": "completed", "createdAt": "2026-12-03T00:00:01Z", "kind": kind, "proposalId": proposalID as Any? ?? NSNull(), "decision": choice as Any? ?? NSNull()]
    }
    private var proposal: [String: Any] {
        let done = decision != nil && !pendingCompletion
        let result: Any
        if done {
            result = ["decision": decision!, "status": decision == "approve" ? "succeeded" : "skipped", "result": decision == "approve" ? ["channelId": "ui-created"] as Any : NSNull(), "reason": decision == "reject" ? "user_denied" : "completed"] as [String: Any]
        } else { result = NSNull() }
        return ["id": "ui-proposal", "conversationId": conversation["id"]!, "executionId": "ui-execution-1", "toolCallId": "ui-call-1", "operation": "channel.create",
                "payload": ["name": "测试频道", "enabled": false], "status": decision == "approve" ? "approved" : decision == "reject" ? "rejected" : "pending",
                "decision": decision as Any? ?? NSNull(), "version": done ? 3 : decision != nil ? 2 : 1,
                "actionStatus": done ? (decision == "approve" ? "succeeded" : "skipped") : decision != nil ? "queued" : "not_started",
                "summary": "创建一个停用的测试频道，可以吗？", "target": ["id": NSNull(), "name": "测试频道", "kind": "channel"],
                "effects": ["仅自己可见，当前保持停用"], "warnings": [], "result": result,
                "preview": NSNull(), "expiresAt": "2099-01-01T00:00:00Z", "createdAt": "2026-12-03T00:00:00Z",
                "decidedAt": decision != nil ? "2026-12-03T00:00:02Z" as Any : NSNull(), "appliedAt": done ? "2026-12-03T00:00:03Z" as Any : NSNull()]
    }
}
#endif
