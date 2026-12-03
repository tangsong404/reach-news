#if DEBUG
import Foundation

/// New asynchronous Ask contract only. Never reads shared legacy history or connects to a server.
final class AskUITestFixture: @unchecked Sendable {
    private let lock = NSLock()
    private let phase: String?
    init(phase: String? = nil) { self.phase = phase }
    private var messages: [[String: Any]] = []
    private var executions: [[String: Any]] = []
    private var decision: String?
    private var decided: Bool { decision != nil }
    private let conversation: [String: Any] = ["id": "ui-ask-conversation", "userId": "ui-fixture-user", "briefId": "ui-fixture-brief", "createdAt": "2026-12-03T00:00:00Z", "updatedAt": "2026-12-03T00:00:00Z"]

    func response(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        lock.lock()
        defer { lock.unlock() }
        let path = request.url!.path
        let payload: Any
        var status = 200
        if path.hasSuffix("/ask") && request.httpMethod == "POST" {
            let body = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: String] ?? [:]
            guard let requestID = body["requestId"], let text = body["message"] else { throw URLError(.badServerResponse) }
            if let old = executions.first(where: { $0["requestId"] as? String == requestID }),
               let message = messages.first(where: { $0["id"] as? String == old["messageId"] as? String }) {
                payload = ["conversation": conversation, "message": message, "execution": old, "reused": true]
            } else {
                let number = executions.count + 1
                let id = "ui-execution-\(number)"
                let message: [String: Any] = ["id": "ui-message-\(number)", "conversationId": conversation["id"]!, "executionId": id, "seq": messages.count + 1, "role": "user", "text": text, "status": "completed", "createdAt": "2026-12-03T00:00:00Z"]
                let execution: [String: Any] = ["id": id, "conversationId": conversation["id"]!, "messageId": message["id"]!, "requestId": requestID, "status": "running", "cancelRequestedAt": NSNull(), "error": NSNull(), "createdAt": "2026-12-03T00:00:00Z", "updatedAt": "2026-12-03T00:00:00Z"]
                messages.append(message)
                if phase != "waiting" && phase != "tool" {
                    let reply = phase == "chat" ? "这是本篇日报的私人测试回复。\n\n这是第二段回复，独立气泡展示。\n\n联网搜索尚未配置。" : "这是本篇日报的私人测试回复。联网搜索尚未配置。"
                    messages.append(["id": "ui-assistant-\(number)", "conversationId": conversation["id"]!, "executionId": id, "seq": messages.count + 1, "role": "assistant", "text": reply, "status": "completed", "createdAt": "2026-12-03T00:00:01Z"])
                }
                executions.append(execution)
                payload = ["conversation": conversation, "message": message, "execution": execution, "reused": false]
            }
            status = 202
        } else if path.hasSuffix("/cancel") {
            let id = path.split(separator: "/").dropLast().last.map(String.init) ?? ""
            guard let index = executions.firstIndex(where: { $0["id"] as? String == id }) else { throw URLError(.badURL) }
            executions[index]["status"] = "cancelled"
            payload = executions[index]
        } else if path.hasSuffix("/decision") {
            let input = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: String]
            guard let choice = input?["decision"], ["approve", "reject"].contains(choice) else { throw URLError(.badServerResponse) }
            if decision == nil { decision = choice }
            payload = proposal
        } else if path.contains("/files/") {
            return (Data("<html>This is plain text, not executable HTML.</html>".utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/plain; charset=utf-8"])!)
        } else {
            payload = ["conversation": conversation, "messages": messages, "executions": executions,
                       "activities": executions.isEmpty ? [] : [["id": "ui-activity", "conversationId": conversation["id"]!, "executionId": "ui-execution-1", "toolName": "get_brief", "title": "读取本篇日报", "status": phase == "tool" ? "running" : "completed", "createdAt": "2026-12-03T00:00:00Z", "finishedAt": "2026-12-03T00:00:01Z", "result": ["status": "completed"]]],
                       "proposals": executions.isEmpty ? [] : [proposal],
                       "artifacts": executions.isEmpty ? [] : [["id": "ui-artifact", "conversationId": conversation["id"]!, "executionId": "ui-execution-1", "name": "分析.txt", "mime": "text/plain", "bytes": 60, "createdAt": "2026-12-03T00:00:01Z"]],
                       "events": [], "nextEventId": 0, "nextMessageSeq": messages.count,
                       "nextExecutionCursor": executions.count, "nextActivityCursor": executions.isEmpty ? 0 : 1,
                       "nextProposalCursor": executions.isEmpty ? 0 : 1, "nextArtifactCursor": executions.isEmpty ? 0 : 1,
                       "hasMore": ["messages": false, "events": false, "executions": false, "activities": false, "proposals": false, "artifacts": false]] as [String: Any]
        }
        return (try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
                HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!)
    }
    private var proposal: [String: Any] {
        let result: Any
        if decision == "approve" { result = ["channelId": "ui-created"] }
        else if decision == "reject" { result = ["rejected": true] }
        else { result = NSNull() }
        return ["id": "ui-proposal", "conversationId": conversation["id"]!, "executionId": "ui-execution-1", "operation": "channel.create",
         "payload": ["name": "测试频道", "enabled": false], "status": decision == "approve" ? "approved" : decision == "reject" ? "rejected" : "pending",
         "result": result,
         "preview": ["target": ["id": NSNull(), "name": "测试频道"], "before": NSNull(), "after": ["name": "测试频道", "enabled": false, "published": false],
                     "changes": [["field": "name", "before": NSNull(), "after": "测试频道"], ["field": "enabled", "before": NSNull(), "after": false]],
                     "sources": [], "enabled": false, "schedule": [:], "timeZone": "Asia/Shanghai", "quota": ["ownedCount": 1, "limit": 10, "afterCount": 2], "warnings": []],
         "expiresAt": "2099-01-01T00:00:00Z", "createdAt": "2026-12-03T00:00:00Z", "decidedAt": decided ? "2026-12-03T00:00:01Z" : NSNull()]
    }
}
#endif
