#if DEBUG
import Foundation

/// Fictional, in-memory v3 UI server. The v2 simulator remains unchanged for unit tests.
/// No network, credentials, production data or model calls are used here.
final class AskAgentUITestFixture: @unchecked Sendable {
    private let lock = NSLock()
    private let phase: String?
    private var legacy: AskUITestFixture
    private var generation = 1
    private var bootstrapCount = 0
    private var prompt = ""
    private var promptVersion = 1
    private var frozenExecutions: [String: [String: Any]] = [:]
    private var current: [String: Any] = [:]
    private var revision = 0
    private var lastState: [String: Any] = [:]
    private var statusEvents: [[String: Any]] = []
    private var restoredMessages: [[String: Any]] = []
    private var liveMessageOffset = 0
    private var snapshots: [[String: Any]] = []
    private var messageReceipts: [String: (input: Data, receipt: [String: Any])] = [:]
    private var contextReceipts: [String: (input: Data, receipt: [String: Any], status: Int)] = [:]
    private static let timestamp = "2026-12-04T00:00:00Z"
    private var conversationID: String { generation == 1 ? "ui-ask-conversation" : "ui-ask-conversation-\(generation)" }
    private let capabilities: [String: Bool] = ["approvalContinuation": true, "askPromptEditable": true,
                                               "persistentAgent": true, "contextSnapshots": true, "messageSegments": true]

    init(phase: String? = nil) {
        self.phase = phase
        self.legacy = AskUITestFixture(phase: phase)
        let count = min(300, max(0, Int(ProcessInfo.processInfo.environment["UI_TEST_AGENT_HISTORY_COUNT"] ?? "0") ?? 0))
        if count > 0 {
            restoredMessages = (1...count).map { index in
                ["id": "ui-history-\(index)", "conversationId": conversationID, "executionId": NSNull(), "seq": index,
                 "role": index % 2 == 0 ? "assistant" : "user", "text": "历史第\(index)条 · 搜索归档线索", "status": "completed",
                 "createdAt": Self.timestamp, "kind": "text", "proposalId": NSNull(), "decision": NSNull(), "segmentSeq": NSNull(), "isFinal": NSNull()]
            }
        }
    }

    func response(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        lock.lock(); defer { lock.unlock() }
        guard let url = request.url else { throw URLError(.badURL) }
        let path = url.path
        let method = request.httpMethod ?? "GET"
        if current.isEmpty { try refreshContext() }
        if path == "/api/v1/ask", method == "GET" {
            bootstrapCount += 1
            if bootstrapCount == 2, ProcessInfo.processInfo.environment["UI_TEST_AGENT_REFRESH_MODE"] == "change" {
                try replaceContext(messages: [])
            }
            try refreshContext()
            var bootstrapCapabilities = capabilities
            bootstrapCapabilities["personalPrompt"] = true
            return try json(["protocolVersion": 3, "capabilities": bootstrapCapabilities,
                             "agent": agent, "state": state(), "context": messagePage(current, after: 0, limit: min(100, max(1, Int(query(request, "limit") ?? "100") ?? 100)))], request)
        }
        let briefAlias = path == "/api/v1/briefs/ui-fixture-brief/ask"
        if (path == "/api/v1/ask/messages" || briefAlias), method == "POST" {
            var input = try body(request)
            if briefAlias { input["sourceBriefId"] = "ui-fixture-brief" }
            guard let key = input["requestId"] as? String, let text = input["message"] as? String,
                  !key.isEmpty, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return try failure("invalid_message", status: 400, request)
            }
            let fingerprint = try JSONSerialization.data(withJSONObject: ["message": text, "sourceBriefId": input["sourceBriefId"] ?? NSNull()], options: [.sortedKeys])
            if let previous = messageReceipts[key] {
                guard previous.input == fingerprint else { return try failure("request_id_conflict", status: 409, request) }
                var receipt = previous.receipt
                receipt["agent"] = agent; receipt["state"] = state(); receipt["reused"] = true
                if briefAlias { receipt.removeValue(forKey: "state") }
                return try json(receipt, request, status: 202)
            }
            if frozenExecutions[key] == nil {
                frozenExecutions[key] = ["contextGeneration": generation, "personalPromptVersion": promptVersion,
                                         "sourceBriefId": input["sourceBriefId"] ?? NSNull()]
            }
            var bridge = request
            bridge.url = URL(string: "https://ui-fixture.invalid/api/v1/briefs/ui-fixture-brief/ask")!
            let (data, _) = try legacy.response(bridge)
            var receipt = try upgraded(JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            if let execution = receipt["execution"] as? [String: Any] { mergeExecution(execution) }
            receipt["agent"] = agent
            receipt["state"] = state()
            messageReceipts[key] = (fingerprint, receipt)
            if briefAlias { receipt.removeValue(forKey: "state") }
            return try json(receipt, request, status: 202)
        }
        if path == "/api/v1/ask/snapshots" || path == "/api/v1/ask/clear" || path == "/api/v1/ask/archive" || path.hasPrefix("/api/v1/ask/snapshots/") {
            return try contextOperation(request)
        }
        if path == "/api/v1/ask/agent" {
            if method == "PATCH" {
                let input = try body(request)
                guard let value = input["prompt"] as? String, let version = input["expectedVersion"] as? Int else {
                    return try failure("invalid_personal_prompt", status: 400, request)
                }
                guard version == promptVersion else { return try failure("prompt_version_conflict", status: 409, request) }
                prompt = value; promptVersion += 1
            } else if method != "GET" { throw URLError(.unsupportedURL) }
            return try json(agent, request)
        }
        if path == "/api/v1/ask/state", method == "GET" {
            try refreshContext()
            return try json(state(), request)
        }
        if path == "/api/v1/ask/events", method == "GET" {
            try refreshContext()
            let status = state()
            let after = Int(query(request, "after") ?? "0") ?? 0
            let epochEvents = statusEvents.filter { ($0["payload"] as? [String: Any])?["epoch"] as? String == status["epoch"] as? String }
            let limit = min(100, max(1, Int(query(request, "limit") ?? "100") ?? 100))
            let remaining = epochEvents.filter { ($0["id"] as? Int ?? 0) > after }
            let page = Array(remaining.prefix(limit))
            if request.value(forHTTPHeaderField: "Accept") == "text/event-stream" { return try eventStream(page, request) }
            return try json(["status": status, "events": page,
                             "nextEventId": page.last?["id"] ?? after, "hasMore": remaining.count > page.count], request)
        }
        if path == "/api/v1/briefs/ui-fixture-brief/ask", method == "GET" {
            try refreshContext()
            var context = current
            context["state"] = state()
            context["items"] = (current["messages"] as? [[String: Any]] ?? []).map { message in
                var item = message; item["message"] = message["text"]; return item
            }
            return try json(context, request)
        }
        if path.hasPrefix("/api/v1/ask/conversations/") {
            let parts = path.split(separator: "/").map(String.init)
            guard parts.count >= 5, parts[4] == conversationID else { return try failure("not_found", status: 404, request) }
            if (parts.count == 5 || (parts.count == 6 && parts[5] == "events")), method == "GET" {
                if parts.last == "events", request.value(forHTTPHeaderField: "Accept") == "text/event-stream" {
                    return try eventStream([], request)
                }
                try refreshContext()
                var context = messagePage(current, after: max(0, Int(query(request, "messageAfter") ?? "0") ?? 0), limit: min(100, max(1, Int(query(request, "limit") ?? "100") ?? 100)))
                context["state"] = state()
                return try json(context, request)
            }
            if path.contains("/files/") { return try legacy.response(request) }
            if path.hasSuffix("/decision") || path.hasSuffix("/cancel") || path.hasSuffix("/receipt") {
                let (data, response) = try legacy.response(request)
                let output = try upgraded(JSONSerialization.jsonObject(with: data))
                if path.hasSuffix("/cancel"), let execution = output as? [String: Any] { mergeExecution(execution) }
                if path.hasSuffix("/decision"), let receipt = output as? [String: Any], let execution = receipt["execution"] as? [String: Any] { mergeExecution(execution) }
                return try json(output, request, status: response.statusCode)
            }
        }
        throw URLError(.unsupportedURL) // Never send an unhandled request to a real server.
    }

    private func messagePage(_ value: [String: Any], after: Int, limit: Int) -> [String: Any] {
        var copy = value
        let remaining = (value["messages"] as? [[String: Any]] ?? []).filter { ($0["seq"] as? Int ?? 0) > after }
        let page = Array(remaining.prefix(limit))
        copy["messages"] = page
        copy["nextMessageSeq"] = page.last?["seq"] ?? after
        var more = value["hasMore"] as? [String: Bool] ?? [:]
        more["messages"] = remaining.count > page.count
        copy["hasMore"] = more
        return copy
    }

    private var conversation: [String: Any] {
        ["id": conversationID, "userId": "ui-fixture-user", "briefId": NSNull(), "kind": "agent",
         "createdAt": Self.timestamp, "updatedAt": Self.timestamp]
    }
    private var agent: [String: Any] {
        ["id": "ui-ask-agent", "userId": "ui-fixture-user", "activeConversationId": conversationID,
         "userPrompt": prompt, "promptVersion": promptVersion, "contextGeneration": generation,
         "createdAt": Self.timestamp, "updatedAt": Self.timestamp, "contextStatus": "available"]
    }
    private func refreshContext() throws {
        let request = URLRequest(url: URL(string: "https://ui-fixture.invalid/api/v1/briefs/ui-fixture-brief/ask")!)
        let (data, _) = try legacy.response(request)
        current = try upgraded(JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        current["protocolVersion"] = 3
        current["capabilities"] = capabilities
        current["conversation"] = conversation
        let oldMessages = current["messages"] as? [[String: Any]] ?? []
        var live: [[String: Any]] = []
        for message in oldMessages {
            let texts: [String]
            let text = message["text"] as? String ?? ""
            if message["role"] as? String == "assistant", text.contains("<message_break/>") {
                // Migrate the legacy simulator's explicit marker, never emit it on v3 wire.
                texts = text.components(separatedBy: "<message_break/>")
            } else if phase == "chat", text == "已创建测试频道，当前保持停用。\n\n这是第二段回复，独立气泡展示。\n\n联网搜索尚未配置。" {
                // Explicit synthetic chat script, NOT a general paragraph-splitting policy.
                texts = ["已创建测试频道，当前保持停用。", "这是第二段回复，独立气泡展示。", "联网搜索尚未配置。"]
            } else { texts = [text] }
            for (index, text) in texts.enumerated() {
                var segment = message
                segment["text"] = text
                segment["seq"] = restoredMessages.count + live.count + 1
                if texts.count > 1 {
                    if index > 0 { segment["id"] = (message["id"] as? String ?? "ui-assistant") + "-segment-\(index + 1)" }
                    segment["segmentSeq"] = index + 1
                    segment["isFinal"] = index == texts.count - 1 ? 1 : 0
                }
                live.append(segment)
            }
        }
        liveMessageOffset = live.count - oldMessages.count
        current["messages"] = restoredMessages + live
        current["nextMessageSeq"] = restoredMessages.count + live.count
    }
    /// Upgrade typed rows, not arbitrary proposal payload/result objects. Legacy v2 grants are preserved.
    private func upgraded(_ value: Any) throws -> Any {
        if let array = value as? [Any] { return try array.map(upgraded) }
        guard var object = value as? [String: Any] else { return value }
        if object["conversationId"] != nil { object["conversationId"] = conversationID }
        if object["briefId"] != nil, object["userId"] != nil, object["id"] != nil { return conversation }
        if object["messageId"] != nil, let key = object["requestId"] as? String {
            let frozen = frozenExecutions[key] ?? ["contextGeneration": generation, "personalPromptVersion": promptVersion, "sourceBriefId": NSNull()]
            for (key, value) in frozen { object[key] = value }
            return object
        }
        if object["role"] != nil, object["seq"] != nil {
            let assistant = object["role"] as? String == "assistant"
            object["seq"] = (object["seq"] as? Int ?? 0) + restoredMessages.count + liveMessageOffset
            object["segmentSeq"] = assistant ? 1 as Any : NSNull()
            object["isFinal"] = assistant ? 1 as Any : NSNull()
            return object
        }
        // Proposal public payload, preview and legacy result must not be recursively redesigned.
        if object["operation"] != nil { return object }
        for (key, value) in object { object[key] = try upgraded(value) }
        return object
    }
    private func mergeExecution(_ execution: [String: Any]) {
        var executions = current["executions"] as? [[String: Any]] ?? []
        if let index = executions.firstIndex(where: { $0["id"] as? String == execution["id"] as? String }) { executions[index] = execution }
        else { executions.append(execution) }
        current["executions"] = executions
    }
    private func state() -> [String: Any] {
        let executions = current["executions"] as? [[String: Any]] ?? []
        let active = executions.first { ["queued", "running", "waiting_approval"].contains($0["status"] as? String ?? "") }
        let activity = (current["activities"] as? [[String: Any]] ?? []).first { $0["status"] as? String == "running" && $0["executionId"] as? String == active?["id"] as? String }
        var phase = active?["status"] as? String ?? "idle"
        if phase == "running", activity != nil { phase = "tool_running" }
        var status: [String: Any] = ["agentId": "ui-ask-agent", "conversationId": conversationID,
                                     "epoch": "ui-ask-agent:\(generation)", "phase": phase,
                                     "queueCount": executions.filter { $0["status"] as? String == "queued" }.count,
                                     "activeExecutionId": phase == "queued" ? NSNull() : (active?["id"] ?? NSNull()),
                                     "waitingRequestId": active?["waitingRequestId"] ?? NSNull(), "runningActivity": NSNull()]
        if phase == "tool_running", let activity {
            status["runningActivity"] = activity.filter { ["id", "toolName", "title", "status"].contains($0.key) }
        }
        if !NSDictionary(dictionary: status).isEqual(to: lastState) {
            revision += 1; lastState = status
            var payload = status; payload["revision"] = revision
            statusEvents.append(["id": 1000 + revision, "type": "agent.status", "payload": payload, "createdAt": Self.timestamp])
        }
        status["revision"] = max(1, revision)
        return status
    }
    private func contextOperation(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        let path = request.url!.path
        let method = request.httpMethod ?? "GET"
        let parts = path.split(separator: "/").map(String.init)
        if method == "GET", path == "/api/v1/ask/snapshots" {
            let after = query(request, "after") ?? ""
            let limit = min(100, max(1, Int(query(request, "limit") ?? "50") ?? 50))
            let remaining = snapshots.filter { ($0["id"] as? String ?? "") > after }
                .sorted { ($0["id"] as? String ?? "") < ($1["id"] as? String ?? "") }
            let page = Array(remaining.prefix(limit)).map(metadata)
            let more = remaining.count > page.count
            return try json(["items": page, "hasMore": more,
                             "nextCursor": more ? (page.last?["id"] ?? NSNull()) : NSNull()], request)
        }
        if method == "GET", parts.count == 5, parts[3] == "snapshots" {
            guard let detail = snapshots.first(where: { $0["id"] as? String == parts[4] }) else {
                return try failure("not_found", status: 404, request)
            }
            return try json(detail, request)
        }
        guard method == "POST" else { throw URLError(.unsupportedURL) }
        let action: String
        if path == "/api/v1/ask/snapshots" { action = "save" }
        else if path == "/api/v1/ask/clear" { action = "clear" }
        else if path == "/api/v1/ask/archive" { action = "archive" }
        else if parts.count == 6, parts[3] == "snapshots", parts[5] == "restore" { action = "restore" }
        else { throw URLError(.unsupportedURL) }
        let input = try body(request)
        guard let key = input["requestId"] as? String, !key.isEmpty,
              let expected = input["expectedConversationId"] as? String, !expected.isEmpty else {
            return try failure("invalid_snapshot_input", status: 400, request)
        }
        let fingerprint = try JSONSerialization.data(withJSONObject: ["path": path, "body": input], options: [.sortedKeys])
        if let previous = contextReceipts[key] {
            guard previous.input == fingerprint else { return try failure("request_id_conflict", status: 409, request) }
            var receipt = previous.receipt
            receipt["agent"] = agent; receipt["state"] = state(); receipt["reused"] = true
            return try json(receipt, request, status: previous.status)
        }
        guard expected == conversationID else { return try failure("context_changed", status: 409, request) }
        // Consult execution state, not whether a stale proposal happens to exist.
        // In particular a pending chat approval remains busy and is never implicitly decided.
        try refreshContext()
        guard state()["phase"] as? String == "idle" else { return try failure("context_busy", status: 409, request) }
        let name = input["name"] as? String ?? ""
        guard name.utf16.count <= 240,
              name.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && $0.properties.generalCategory != .format }) else {
            return try failure("invalid_snapshot_name", status: 400, request)
        }
        var selected: [String: Any]?
        var safetyID: Any = NSNull()
        switch action {
        case "save": selected = makeSnapshot(name: name)
        case "archive":
            selected = makeSnapshot(name: name)
            try replaceContext(messages: [])
        case "clear": try replaceContext(messages: [])
        case "restore":
            guard let snapshot = snapshots.first(where: { $0["id"] as? String == parts[4] }) else {
                return try failure("not_found", status: 404, request)
            }
            selected = metadata(snapshot)
            if !(current["messages"] as? [[String: Any]] ?? []).isEmpty || !(current["artifacts"] as? [[String: Any]] ?? []).isEmpty {
                safetyID = makeSnapshot(name: "Before restore")["id"] ?? NSNull()
            }
            try replaceContext(messages: snapshot["messages"] as? [[String: Any]] ?? [])
        default: throw URLError(.unsupportedURL)
        }
        var receipt: [String: Any] = ["conversation": conversation, "agent": agent, "state": state(), "reused": false]
        if let selected { receipt["snapshot"] = selected }
        if action == "restore" { receipt["safetySnapshotId"] = safetyID }
        let status = action == "save" || action == "archive" ? 201 : 200
        contextReceipts[key] = (fingerprint, receipt, status)
        return try json(receipt, request, status: status)
    }
    private func metadata(_ snapshot: [String: Any]) -> [String: Any] {
        snapshot.filter { ["id", "name", "createdAt", "available", "status", "fileCount", "bytes", "readOnly"].contains($0.key) }
    }
    private func makeSnapshot(name: String) -> [String: Any] {
        let id = String(format: "asnap_00000000-0000-4000-8000-%012d", snapshots.count + 1)
        let messages = (current["messages"] as? [[String: Any]] ?? []).map { message in
            message.filter { ["id", "seq", "role", "text", "status", "kind", "createdAt"].contains($0.key) }
        }
        let activities = (current["activities"] as? [[String: Any]] ?? []).filter { $0["status"] as? String == "completed" }.map { activity in
            activity.filter { ["toolName", "title", "status", "args", "result", "createdAt", "finishedAt"].contains($0.key) }
        }
        let audits = (current["proposals"] as? [[String: Any]] ?? []).map { proposal -> [String: Any] in
            var audit = proposal.filter { ["id", "operation", "summary", "status", "decision", "actionStatus", "result", "createdAt", "decidedAt", "appliedAt"].contains($0.key) }
            audit["readOnly"] = true
            return audit
        }
        // The old simulator's download is a fixed text response, not an actual mutable file workspace.
        // Snapshots expose only frozen public materials, never a live artifact grant or host path.
        let detail: [String: Any] = ["id": id, "name": name, "createdAt": Self.timestamp,
                                    "available": true, "status": "available", "fileCount": 0, "bytes": 0, "readOnly": true,
                                    "files": [], "version": 1, "messages": messages, "activities": activities,
                                    "auditReceipts": audits, "transcript": [], "origins": [],
                                    "eventHighWater": current["nextEventId"] ?? 0, "artifacts": []]
        snapshots.append(detail)
        return metadata(detail)
    }
    private func replaceContext(messages: [[String: Any]]) throws {
        generation += 1
        liveMessageOffset = 0
        legacy = AskUITestFixture(phase: phase)
        restoredMessages = messages.enumerated().map { index, message in
            ["id": "ui-restored-\(generation)-\(index + 1)", "conversationId": conversationID,
             "executionId": NSNull(), "seq": index + 1, "role": message["role"] ?? "assistant",
             "text": message["text"] ?? "", "status": "completed", "kind": "text", "createdAt": Self.timestamp,
             "proposalId": NSNull(), "decision": NSNull(), "segmentSeq": NSNull(), "isFinal": NSNull()]
        }
        try refreshContext()
    }
    private func eventStream(_ events: [[String: Any]], _ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        var text = ": connected offline UI fixture\n\n"
        for event in events {
            let data = try JSONSerialization.data(withJSONObject: event, options: [.sortedKeys])
            text += "id: \(event["id"] as? Int ?? 0)\nevent: \(event["type"] as? String ?? "agent.status")\ndata: \(String(decoding: data, as: UTF8.self))\n\n"
        }
        return (Data(text.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                                headerFields: ["Content-Type": "text/event-stream", "Cache-Control": "no-store"])!)
    }
    private func body(_ request: URLRequest) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: request.httpBody ?? Data("{}".utf8)) as? [String: Any] ?? [:]
    }
    private func query(_ request: URLRequest, _ name: String) -> String? {
        URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == name }?.value
    }
    private func failure(_ code: String, status: Int, _ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        try json(["error": ["code": code, "message": "离线测试请求未完成"]], request, status: status)
    }
    private func json(_ payload: Any, _ request: URLRequest, status: Int = 200) throws -> (Data, HTTPURLResponse) {
        (try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
         HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store"])!)
    }
}
#endif
