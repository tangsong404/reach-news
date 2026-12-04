import Foundation

/// The persistent owner identity is independent of the replaceable active context.
struct AskAgent: Codable, Equatable, Identifiable {
    let id: String
    let userId: String
    let activeConversationId: String
    let userPrompt: String
    let promptVersion: Int
    let contextGeneration: Int
    let createdAt: String
    let updatedAt: String
    let contextStatus: String
}

/// Bootstrap capabilities are deliberately distinct from the five context capabilities.
struct AskAgentCapabilities: Codable, Equatable {
    let persistentAgent: Bool
    let contextSnapshots: Bool
    let messageSegments: Bool
    let approvalContinuation: Bool
    let askPromptEditable: Bool
    let personalPrompt: Bool

    var supported: Bool {
        persistentAgent && contextSnapshots && messageSegments
            && approvalContinuation && askPromptEditable && personalPrompt
    }
}

struct AskAgentRunningActivity: Codable, Equatable, Identifiable {
    let id: String
    let toolName: String
    let title: String
    let status: String
}

/// No timestamp: only the server's persistent revision orders status updates.
struct AskAgentState: Codable, Equatable {
    let agentId: String
    let conversationId: String?
    let epoch: String
    let revision: Int
    let phase: String
    let queueCount: Int
    let activeExecutionId: String?
    let waitingRequestId: String?
    let runningActivity: AskAgentRunningActivity?
    var lastError: String? = nil

    var busy: Bool {
        ["queued", "running", "tool_running", "waiting_approval", "cancelling"].contains(phase)
    }
}

/// This is not a conversation Event; neither its envelope nor its cursor is interchangeable.
struct AskAgentStatusEvent: Codable, Equatable, Identifiable {
    let id: Int
    let type: String
    let payload: AskAgentState
    let createdAt: String
}
struct AskAgentEventPage: Decodable {
    let status: AskAgentState
    let events: [AskAgentStatusEvent]
    let nextEventId: Int
    let hasMore: Bool
}
struct AskAgentBootstrap: Decodable {
    let protocolVersion: Int
    let capabilities: AskAgentCapabilities
    let agent: AskAgent
    let state: AskAgentState
    let context: AskSnapshot?
    var supported: Bool { protocolVersion == 3 && capabilities.supported }
}
struct AskAgentMessageReceipt: Decodable {
    let agent: AskAgent
    let conversation: AskConversation
    let execution: AskExecution
    let message: AskMessage
    let reused: Bool
    let state: AskAgentState
}

/// Conversation routes add state; bootstrap.context uses the same data without state.
typealias AskContextSnapshot = AskSnapshot

struct AskContextArchiveMetadata: Codable, Equatable, Identifiable {
    let id: String
    let name: String
    let createdAt: String
    let available: Bool
    let status: String
    let fileCount: Int
    let bytes: Int
    let readOnly: Bool
}
struct AskContextArchiveList: Decodable {
    let items: [AskContextArchiveMetadata]
    let hasMore: Bool
    /// Opaque snapshot ID, never an event ID or an integer offset.
    let nextCursor: String?
}

/// Read-only, sanitized materials. These types intentionally have no live grants,
/// execution leases, model checkpoint or host download URL.
struct AskContextArchiveDetail: Decodable, Identifiable {
    let id: String
    let name: String
    let createdAt: String
    let available: Bool
    let status: String
    let fileCount: Int
    let bytes: Int
    let readOnly: Bool
    let files: [AskContextArchiveFile]
    let version: Int
    let messages: [AskContextArchiveMessage]
    let activities: [AskContextArchiveActivity]
    let auditReceipts: [AskContextArchiveAuditReceipt]
    /// Audit text only. Display messages, not both collections as duplicate chat bubbles.
    let transcript: [AskContextArchiveTranscript]
    let origins: [AskContextArchiveOrigin]
    let eventHighWater: Int
    let artifacts: [AskContextArchiveArtifact]
}
struct AskContextArchiveFile: Decodable, Equatable {
    /// Validated workspace-relative material path; not a downloadable host path.
    let path: String
    let type: String
    let bytes: Int?
    let sha256: String?
}
struct AskContextArchiveMessage: Decodable, Equatable, Identifiable {
    let id: String
    let seq: Int
    let role: String
    let text: String
    let status: String
    let kind: String
    let createdAt: String
}
struct AskContextArchiveActivity: Decodable, Equatable {
    let toolName: String
    let title: String
    let status: String
    let args: [String: AskValue]
    let result: [String: AskValue]
    let createdAt: String
    let finishedAt: String?
}
struct AskContextArchiveAuditReceipt: Decodable, Equatable, Identifiable {
    let id: String
    let operation: String
    let summary: String?
    let status: String
    let decision: String?
    let actionStatus: String
    /// The documented public action/legacy result, never an executable proposal payload.
    let result: AskValue?
    let createdAt: String
    let decidedAt: String?
    let appliedAt: String?
    let readOnly: Bool
}
struct AskContextArchiveTranscript: Decodable, Equatable {
    let role: String
    let content: [AskContextArchiveText]
}
struct AskContextArchiveText: Decodable, Equatable {
    let type: String
    let text: String
}
struct AskContextArchiveOrigin: Decodable, Equatable {
    let snapshotId: String
    /// An audit high-water mark, never the current conversation replay cursor.
    let eventHighWater: Int
}
struct AskContextArchiveArtifact: Decodable, Equatable, Identifiable {
    let id: String
    let path: String
    let name: String
    let mime: String
    let bytes: Int
    let createdAt: String
}
struct AskSaveReceipt: Decodable {
    let snapshot: AskContextArchiveMetadata
    let conversation: AskConversation
    let agent: AskAgent
    let reused: Bool
    let state: AskAgentState
}
struct AskClearReceipt: Decodable {
    let conversation: AskConversation
    let agent: AskAgent
    let reused: Bool
    let state: AskAgentState
}
struct AskRestoreReceipt: Decodable {
    let snapshot: AskContextArchiveMetadata
    let conversation: AskConversation
    let safetySnapshotId: String?
    let agent: AskAgent
    let reused: Bool
    let state: AskAgentState
}

/// Fixed-contract wire gate, not a general-purpose JSON Schema implementation.
/// The local descriptors below are copied from the source contract. No external
/// references, runtime downloads, validator packages or resource-bundle lookup.
/// Validate before Decodable: Optional alone cannot distinguish missing from null.
enum AskV3Wire {
    static func validate(_ data: Data, kind: String) throws {
        try validate(JSONDecoder().decode(AskValue.self, from: data), kind: kind)
    }

    static func validate(_ value: AskValue, kind: String) throws {
        let aliases = [
            "bootstrap": "AgentBootstrap", "agent": "Agent", "state": "AgentState",
            "statusEvent": "AgentStatusEvent", "agentEvent": "AgentStatusEvent", "eventPage": "AgentEventPage",
            "messageReceipt": "AgentMessageReceipt", "contextSnapshot": "ContextSnapshot",
            "snapshot": "ContextSnapshot", "contextData": "ContextData",
            "archives": "SnapshotList", "archiveDetail": "SnapshotDetail", "archiveMetadata": "SnapshotMetadata",
            "save": "SaveReceipt", "clear": "ClearReceipt", "restore": "RestoreReceipt",
            "message": "Message", "execution": "Execution", "event": "Event",
            "decision": "DecisionReceipt", "minimal": "MinimalReceipt",
            "briefMessageReceipt": "BriefMessageReceipt", "briefContextSnapshot": "BriefContextSnapshot",
            "messageRequest": "MessageRequest", "personalPromptRequest": "PersonalPromptRequest",
            "contextRequest": "ContextRequest", "saveRequest": "SaveRequest"
        ]
        let name = aliases[kind] ?? kind
        guard let rule = definitions.object[name], matches(value, rule: rule, depth: 0),
              publicMaterialsAreSafe(value, definition: name) else {
            throw AskClientError.protocolMismatch
        }
        // Preserve the independent v2 safe projection's stricter runtime checks.
        if name == "MinimalReceipt" { try AskV2Wire.validate(value, kind: "minimal") }
    }

    private static func matches(_ value: AskValue, rule: AskValue, depth: Int) -> Bool {
        guard depth < 128, case .object(let fields) = rule else { return false }
        func match(_ other: AskValue, _ nested: AskValue) -> Bool {
            matches(other, rule: nested, depth: depth + 1)
        }
        if let reference = fields["$ref"]?.string {
            let prefix = "#/$defs/"
            guard reference.hasPrefix(prefix),
                  let target = definitions.object[String(reference.dropFirst(prefix.count))],
                  match(value, target) else { return false }
        }
        if let constant = fields["const"], value != constant { return false }
        if let choices = fields["enum"], !choices.array.contains(value) { return false }
        if let types = fields["type"] {
            let names = types.string.map { [$0] } ?? types.array.compactMap(\.string)
            guard names.contains(where: { hasType(value, $0) }) else { return false }
        }
        if let choices = fields["anyOf"], !choices.array.contains(where: { match(value, $0) }) { return false }
        if let choices = fields["oneOf"], choices.array.filter({ match(value, $0) }).count != 1 { return false }
        if let constraints = fields["allOf"], !constraints.array.allSatisfy({ match(value, $0) }) { return false }
        if let condition = fields["if"], match(value, condition), let then = fields["then"], !match(value, then) { return false }

        switch value {
        case .object(let object):
            if let required = fields["required"], !required.array.allSatisfy({ key in
                key.string.map { object.keys.contains($0) } == true
            }) { return false }
            if let minimum = integer(fields["minProperties"]), object.count < minimum { return false }
            let properties = fields["properties"]?.object ?? [:]
            for (key, fieldValue) in object {
                if let property = properties[key] {
                    if !match(fieldValue, property) { return false }
                } else if let additional = fields["additionalProperties"] {
                    if additional == .bool(false) { return false }
                    if case .object = additional, !match(fieldValue, additional) { return false }
                }
            }
        case .array(let array):
            if let minimum = integer(fields["minItems"]), array.count < minimum { return false }
            if let maximum = integer(fields["maxItems"]), array.count > maximum { return false }
            if fields["uniqueItems"] == .bool(true), Set(array).count != array.count { return false }
            if let items = fields["items"], !array.allSatisfy({ match($0, items) }) { return false }
        case .string(let string):
            // Schema counts Unicode code points rather than Swift grapheme clusters.
            let count = string.unicodeScalars.count
            if let minimum = integer(fields["minLength"]), count < minimum { return false }
            if let maximum = integer(fields["maxLength"]), count > maximum { return false }
            if let pattern = fields["pattern"]?.string,
               string.range(of: pattern, options: .regularExpression) == nil { return false }
            if fields["format"]?.string == "date-time", !isDateTime(string) { return false }
        case .number(let number):
            if !number.isFinite { return false }
            if case .number(let minimum)? = fields["minimum"], number < minimum { return false }
            if case .number(let maximum)? = fields["maximum"], number > maximum { return false }
        default: break
        }
        return true
    }

    private static func hasType(_ value: AskValue, _ type: String) -> Bool {
        switch (value, type) {
        case (.object, "object"), (.array, "array"), (.string, "string"), (.bool, "boolean"), (.null, "null"):
            return true
        case (.number(let value), "number"): return value.isFinite
        case (.number, "integer"): return AskV2Wire.integer(value) != nil
        default: return false // In particular, JSON true is never numeric 1.
        }
    }
    private static func integer(_ value: AskValue?) -> Int? {
        value.flatMap { AskV2Wire.integer($0) }
    }
    private static func isDateTime(_ value: String) -> Bool {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if formatter.date(from: value) != nil { return true }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: value) != nil
    }
    private static func publicMaterialsAreSafe(_ value: AskValue, definition: String) -> Bool {
        if definition == "AgentState", value.object["lastError"] != nil, value["phase"].string != "error" { return false }
        if definition == "SnapshotDetail" {
            for entry in value["files"].array + value["artifacts"].array {
                guard let path = entry["path"].string, isRelativeMaterialPath(path) else { return false }
            }
        }
        // Apply the additional state invariant inside every envelope as well.
        switch value {
        case .object(let object):
            if object["agentId"] != nil, object["epoch"] != nil,
               object["lastError"] != nil, object["phase"]?.string != "error" { return false }
            return object.values.allSatisfy { publicMaterialsAreSafe($0, definition: "") }
        case .array(let array): return array.allSatisfy { publicMaterialsAreSafe($0, definition: "") }
        default: return true
        }
    }
    private static func isRelativeMaterialPath(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") && !path.contains("\\") && !path.contains(":")
            && !path.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
            && path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }

    // Source-aligned descriptor table. Kept in code so release decoding cannot
    // accidentally depend on test fixtures being copied into the app bundle.
    private static let definitions: AskValue = {
        guard let value = try? JSONDecoder().decode(AskValue.self, from: Data(descriptorJSON.utf8)) else { return .null }
        return value
    }()

    private static let descriptorJSON = #"""
{
  "JsonValue": {"anyOf":[{"type":["string","number","boolean","null"]},{"type":"array","items":{"$ref":"#/$defs/JsonValue"}},{"type":"object","additionalProperties":{"$ref":"#/$defs/JsonValue"}}]},
  "Decision": {"enum":["approve","reject"]},
  "NullableDecision": {"anyOf":[{"$ref":"#/$defs/Decision"},{"type":"null"}]},
  "Operation": {"enum":["channel.create","channel.edit","channel.delete","channel.subscribe","channel.unsubscribe","follow.create","follow.cancel"]},
  "ProposalStatus": {"enum":["pending","approved","rejected","expired","invalidated"]},
  "ActionStatus": {"enum":["not_started","queued","running","succeeded","failed","skipped"]},
  "ExecutionStatus": {"enum":["queued","running","waiting_approval","completed","failed","cancelled"]},
  "Schedule": {"type":"object","properties":{"mon":{"type":"array","items":{"type":"string","pattern":"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"},"maxItems":24,"uniqueItems":true},"tue":{"type":"array","items":{"type":"string","pattern":"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"},"maxItems":24,"uniqueItems":true},"wed":{"type":"array","items":{"type":"string","pattern":"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"},"maxItems":24,"uniqueItems":true},"thu":{"type":"array","items":{"type":"string","pattern":"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"},"maxItems":24,"uniqueItems":true},"fri":{"type":"array","items":{"type":"string","pattern":"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"},"maxItems":24,"uniqueItems":true},"sat":{"type":"array","items":{"type":"string","pattern":"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"},"maxItems":24,"uniqueItems":true},"sun":{"type":"array","items":{"type":"string","pattern":"^(?:[01][0-9]|2[0-3]):[0-5][0-9]$"},"maxItems":24,"uniqueItems":true}},"additionalProperties":false},
  "Conversation": {"type":"object","properties":{"id":{"type":"string","minLength":1},"userId":{"type":"string","minLength":1},"briefId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"createdAt":{"type":"string","format":"date-time"},"updatedAt":{"type":"string","format":"date-time"},"kind":{"enum":["agent","brief"]}},"required":["id","userId","briefId","createdAt","updatedAt","kind"],"additionalProperties":false},
  "Message": {"type":"object","properties":{"id":{"type":"string","minLength":1},"conversationId":{"type":"string","minLength":1},"executionId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"seq":{"type":"integer","minimum":1},"role":{"enum":["user","assistant","system"]},"text":{"type":"string"},"status":{"enum":["completed"]},"createdAt":{"type":"string","format":"date-time"},"kind":{"enum":["text","approval_decision"]},"proposalId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"decision":{"$ref":"#/$defs/NullableDecision"},"segmentSeq":{"anyOf":[{"type":"integer","minimum":0},{"type":"null"}]},"isFinal":{"type":["integer","null"],"enum":[null,0,1]}},"required":["id","conversationId","executionId","seq","role","text","status","createdAt","kind","proposalId","decision","segmentSeq","isFinal"],"additionalProperties":false,"allOf":[{"if":{"properties":{"kind":{"const":"approval_decision"}},"required":["kind"]},"then":{"properties":{"role":{"const":"user"},"proposalId":{"type":"string","minLength":1},"decision":{"$ref":"#/$defs/Decision"},"text":{"enum":["同意","拒绝"]}}}}]},
  "Execution": {"type":"object","properties":{"id":{"type":"string","minLength":1},"conversationId":{"type":"string","minLength":1},"messageId":{"type":"string","minLength":1},"requestId":{"type":"string","minLength":1},"status":{"$ref":"#/$defs/ExecutionStatus"},"cancelRequestedAt":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]},"leaseUntil":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]},"error":{"type":["string","null"]},"createdAt":{"type":"string","format":"date-time"},"updatedAt":{"type":"string","format":"date-time"},"waitingRequestId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"resumeReason":{"anyOf":[{"enum":["approval_decision","approval_expired","approval_invalidated"]},{"type":"null"}]},"contextGeneration":{"anyOf":[{"type":"integer","minimum":1},{"type":"null"}]},"sourceBriefId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"personalPromptVersion":{"type":"integer","minimum":0}},"required":["id","conversationId","messageId","requestId","status","cancelRequestedAt","leaseUntil","error","createdAt","updatedAt","waitingRequestId","resumeReason","contextGeneration","sourceBriefId","personalPromptVersion"],"additionalProperties":false},
  "Activity": {"type":"object","properties":{"id":{"type":"string","minLength":1},"conversationId":{"type":"string","minLength":1},"executionId":{"type":"string","minLength":1},"toolName":{"type":"string"},"title":{"type":"string"},"status":{"enum":["running","waiting_approval","completed","failed","cancelled"]},"args":{"type":"object","additionalProperties":{"$ref":"#/$defs/JsonValue"}},"result":{"type":"object","additionalProperties":{"$ref":"#/$defs/JsonValue"}},"createdAt":{"type":"string","format":"date-time"},"finishedAt":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]}},"required":["id","conversationId","executionId","toolName","title","status","args","result","createdAt","finishedAt"],"additionalProperties":false},
  "Artifact": {"type":"object","properties":{"id":{"type":"string","minLength":1},"conversationId":{"type":"string","minLength":1},"executionId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"name":{"type":"string"},"mime":{"type":"string"},"bytes":{"type":"integer","minimum":0},"createdAt":{"type":"string","format":"date-time"}},"required":["id","conversationId","executionId","name","mime","bytes","createdAt"],"additionalProperties":false},
  "ArtifactPresentation": {"type":"object","properties":{"id":{"type":"string","minLength":1},"name":{"type":"string"},"mime":{"type":"string"},"bytes":{"type":"integer","minimum":0}},"required":["id","name","mime","bytes"],"additionalProperties":false},
  "Target": {"type":"object","properties":{"id":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"name":{"type":"string"},"kind":{"enum":["channel","follow"]}},"required":["id","name","kind"],"additionalProperties":false},
  "ChannelConfig": {"type":"object","properties":{"name":{"type":"string"},"prompt":{"type":"string"},"tone":{"type":"string"},"schedule":{"$ref":"#/$defs/Schedule"},"collectorSkillIds":{"type":"array","items":{"type":"string","minLength":1}},"enabled":{"type":"boolean"},"kind":{"enum":["channel","follow"]},"published":{"type":"boolean"},"deleted":{"type":"boolean"}},"required":["name","prompt","tone","schedule","collectorSkillIds","enabled","kind","published","deleted"],"additionalProperties":false},
  "SubscriptionConfig": {"type":"object","properties":{"subscribed":{"type":"boolean"},"color":{"type":["string","null"]}},"required":["subscribed","color"],"additionalProperties":false},
  "PreviewState": {"oneOf":[{"$ref":"#/$defs/ChannelConfig"},{"$ref":"#/$defs/SubscriptionConfig"}]},
  "Preview": {"type":"object","properties":{"operation":{"$ref":"#/$defs/Operation"},"target":{"$ref":"#/$defs/Target"},"before":{"anyOf":[{"$ref":"#/$defs/PreviewState"},{"type":"null"}]},"after":{"$ref":"#/$defs/PreviewState"},"changes":{"type":"array","items":{"type":"object","properties":{"field":{"type":"string"},"before":{"$ref":"#/$defs/JsonValue"},"after":{"$ref":"#/$defs/JsonValue"}},"required":["field","before","after"],"additionalProperties":false}},"sources":{"type":"array","items":{"type":"object","properties":{"id":{"type":"string","minLength":1},"name":{"type":["string","null"]}},"required":["id","name"],"additionalProperties":false}},"enabled":{"anyOf":[{"type":"boolean"},{"type":"null"}]},"schedule":{"anyOf":[{"$ref":"#/$defs/Schedule"},{"type":"null"}]},"timeZone":{"type":"string"},"quota":{"type":"object","properties":{"ownedCount":{"type":"integer","minimum":0},"limit":{"anyOf":[{"type":"integer","minimum":0},{"type":"null"}]},"afterCount":{"type":"integer","minimum":0}},"required":["ownedCount","limit","afterCount"],"additionalProperties":false},"warnings":{"type":"array","items":{"type":"string"}}},"required":["operation","target","before","after","changes","sources","enabled","schedule","timeZone","quota","warnings"],"additionalProperties":false},
  "CreatePayload": {"type":"object","properties":{"name":{"type":"string","maxLength":160,"minLength":1},"prompt":{"type":"string","maxLength":20000},"tone":{"type":"string","maxLength":2000},"schedule":{"$ref":"#/$defs/Schedule"},"collectorSkillIds":{"type":"array","items":{"type":"string","minLength":1,"maxLength":128},"maxItems":20,"uniqueItems":true},"enabled":{"type":"boolean"}},"required":["name"],"additionalProperties":false},
  "FollowPayload": {"type":"object","properties":{"name":{"type":"string","maxLength":160,"minLength":1},"prompt":{"type":"string","maxLength":20000},"tone":{"type":"string","maxLength":2000},"schedule":{"$ref":"#/$defs/Schedule"},"collectorSkillIds":{"type":"array","items":{"type":"string","minLength":1,"maxLength":128},"maxItems":20,"uniqueItems":true},"enabled":{"type":"boolean"},"eventKey":{"type":"string","maxLength":200,"minLength":1}},"required":["name","collectorSkillIds"],"additionalProperties":false},
  "EditPayload": {"type":"object","properties":{"channelId":{"type":"string","maxLength":128,"minLength":1},"name":{"type":"string","maxLength":160,"minLength":1},"prompt":{"type":"string","maxLength":20000},"tone":{"type":"string","maxLength":2000},"schedule":{"$ref":"#/$defs/Schedule"},"collectorSkillIds":{"type":"array","items":{"type":"string","minLength":1,"maxLength":128},"maxItems":20,"uniqueItems":true},"enabled":{"type":"boolean"}},"required":["channelId"],"additionalProperties":false,"minProperties":2},
  "ChannelPayload": {"type":"object","properties":{"channelId":{"type":"string","maxLength":128,"minLength":1}},"required":["channelId"],"additionalProperties":false},
  "SubscribePayload": {"type":"object","properties":{"channelId":{"type":"string","maxLength":128,"minLength":1},"color":{"type":"string","maxLength":64}},"required":["channelId"],"additionalProperties":false},
  "ActionOutput": {"oneOf":[{"type":"object","properties":{"channelId":{"type":"string","minLength":1}},"required":["channelId"],"additionalProperties":false},{"type":"object","properties":{"channelId":{"type":"string","minLength":1},"reused":{"const":true}},"required":["channelId","reused"],"additionalProperties":false},{"type":"object","properties":{"channelId":{"type":"string","minLength":1},"sourceBriefId":{"type":"string","minLength":1}},"required":["channelId","sourceBriefId"],"additionalProperties":false},{"type":"object","properties":{"channelId":{"type":"string","minLength":1},"enabled":{"const":false}},"required":["channelId","enabled"],"additionalProperties":false},{"type":"object","properties":{"channelId":{"type":"string","minLength":1},"subscribed":{"type":"boolean"}},"required":["channelId","subscribed"],"additionalProperties":false}]},
  "ActionResult": {"type":"object","properties":{"decision":{"$ref":"#/$defs/NullableDecision"},"status":{"enum":["succeeded","failed","skipped"]},"reason":{"type":"string"},"result":{"anyOf":[{"$ref":"#/$defs/ActionOutput"},{"type":"null"}]},"accessLost":{"type":"boolean"}},"required":["decision","status","result"],"additionalProperties":false},
  "LegacyProposalResult": {"description":"Retained old low-level proposals are not resumable v2 grants; historical rows may contain these results.","oneOf":[{"$ref":"#/$defs/ActionOutput"},{"type":"object","properties":{"code":{"type":"string"}},"required":["code"],"additionalProperties":false},{"type":"object","properties":{"rejected":{"const":true}},"required":["rejected"],"additionalProperties":false}]},
  "Proposal": {"type":"object","properties":{"id":{"type":"string","minLength":1},"conversationId":{"type":"string","minLength":1},"executionId":{"type":"string","minLength":1},"toolCallId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"operation":{"$ref":"#/$defs/Operation"},"payload":{"type":"object"},"preview":{"anyOf":[{"$ref":"#/$defs/Preview"},{"type":"null"}]},"summary":{"type":["string","null"]},"target":{"anyOf":[{"$ref":"#/$defs/Target"},{"type":"null"}]},"effects":{"type":"array","items":{"type":"string"}},"warnings":{"type":"array","items":{"type":"object","properties":{"code":{"type":"string"},"message":{"type":"string"}},"required":["code","message"],"additionalProperties":false}},"version":{"type":"integer","minimum":1},"status":{"$ref":"#/$defs/ProposalStatus"},"decision":{"$ref":"#/$defs/NullableDecision"},"actionStatus":{"$ref":"#/$defs/ActionStatus"},"result":{"anyOf":[{"$ref":"#/$defs/ActionResult"},{"$ref":"#/$defs/LegacyProposalResult"},{"type":"null"}]},"expiresAt":{"type":"string","format":"date-time"},"createdAt":{"type":"string","format":"date-time"},"decidedAt":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]},"appliedAt":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]}},"required":["id","conversationId","executionId","toolCallId","operation","payload","preview","summary","target","effects","warnings","version","status","decision","actionStatus","result","expiresAt","createdAt","decidedAt","appliedAt"],"additionalProperties":false,"allOf":[{"if":{"properties":{"operation":{"const":"channel.create"}},"required":["operation"]},"then":{"properties":{"payload":{"$ref":"#/$defs/CreatePayload"}}}},{"if":{"properties":{"operation":{"const":"follow.create"}},"required":["operation"]},"then":{"properties":{"payload":{"$ref":"#/$defs/FollowPayload"}}}},{"if":{"properties":{"operation":{"const":"channel.edit"}},"required":["operation"]},"then":{"properties":{"payload":{"$ref":"#/$defs/EditPayload"}}}},{"if":{"properties":{"operation":{"const":"channel.subscribe"}},"required":["operation"]},"then":{"properties":{"payload":{"$ref":"#/$defs/SubscribePayload"}}}},{"if":{"properties":{"operation":{"const":"channel.delete"}},"required":["operation"]},"then":{"properties":{"payload":{"$ref":"#/$defs/ChannelPayload"}}}},{"if":{"properties":{"operation":{"const":"channel.unsubscribe"}},"required":["operation"]},"then":{"properties":{"payload":{"$ref":"#/$defs/ChannelPayload"}}}},{"if":{"properties":{"operation":{"const":"follow.cancel"}},"required":["operation"]},"then":{"properties":{"payload":{"$ref":"#/$defs/ChannelPayload"}}}}]},
  "MinimalResult": {"type":"object","properties":{"decision":{"$ref":"#/$defs/NullableDecision"},"status":{"enum":["succeeded","failed","skipped"]},"reason":{"type":["string","null"]},"result":{"anyOf":[{"type":"object","properties":{"channelId":{"type":"string","minLength":1},"subscribed":{"type":"boolean"}},"required":[],"additionalProperties":false},{"type":"null"}]},"accessLost":{"type":"boolean"}},"required":["decision","status","reason","result","accessLost"],"additionalProperties":false},
  "MinimalReceipt": {"type":"object","properties":{"id":{"type":"string","minLength":1},"conversationId":{"type":"string","minLength":1},"executionId":{"type":"string","minLength":1},"status":{"$ref":"#/$defs/ProposalStatus"},"decision":{"$ref":"#/$defs/NullableDecision"},"actionStatus":{"$ref":"#/$defs/ActionStatus"},"version":{"type":"integer","minimum":1},"appliedAt":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]},"result":{"anyOf":[{"$ref":"#/$defs/MinimalResult"},{"type":"null"}]}},"required":["id","conversationId","executionId","status","decision","actionStatus","version","appliedAt","result"],"additionalProperties":false},
  "DecisionRequest": {"type":"object","properties":{"decision":{"$ref":"#/$defs/Decision"},"requestId":{"type":"string","minLength":1,"maxLength":128,"pattern":"^[^\\u0000-\\u001f\\u007f]+$"},"expectedVersion":{"type":"integer","minimum":1}},"required":["decision","expectedVersion"],"additionalProperties":false},
  "MessageRequest": {"type":"object","properties":{"message":{"type":"string","minLength":1,"maxLength":20000},"requestId":{"type":"string","minLength":1,"maxLength":128},"sourceBriefId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]}},"required":["message"],"additionalProperties":false},
  "DecisionReceipt": {"type":"object","properties":{"proposal":{"$ref":"#/$defs/Proposal"},"execution":{"anyOf":[{"$ref":"#/$defs/Execution"},{"type":"null"}]},"decisionMessage":{"anyOf":[{"$ref":"#/$defs/Message"},{"type":"null"}]},"reused":{"type":"boolean"},"code":{"type":"string"}},"required":["proposal","execution","decisionMessage","reused"],"additionalProperties":false},
  "MessageReceipt": {"type":"object","properties":{"conversation":{"$ref":"#/$defs/Conversation"},"execution":{"$ref":"#/$defs/Execution"},"message":{"$ref":"#/$defs/Message"},"reused":{"type":"boolean"}},"required":["conversation","execution","message","reused"],"additionalProperties":false},
  "ErrorResponse": {"type":"object","properties":{"error":{"type":"object","properties":{"code":{"type":"string"},"message":{"type":"string"}},"required":["code","message"],"additionalProperties":false}},"required":["error"],"additionalProperties":false},
  "AccessRevoked": {"type":"object","properties":{"code":{"const":"not_found"}},"required":["code"],"additionalProperties":false},
  "Event": {"type":"object","properties":{"id":{"type":"integer","minimum":1},"conversationId":{"type":"string","minLength":1},"executionId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"type":{"type":"string"},"createdAt":{"type":"string","format":"date-time"},"payload":{"type":"object"}},"required":["id","conversationId","executionId","type","createdAt","payload"],"additionalProperties":false,"oneOf":[{"properties":{"type":{"enum":["execution.queued"]},"payload":{"type":"object","properties":{"execution":{"$ref":"#/$defs/Execution"},"message":{"$ref":"#/$defs/Message"}},"required":["execution","message"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["execution.waiting_approval"]},"payload":{"type":"object","properties":{"execution":{"$ref":"#/$defs/Execution"}},"required":["execution"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["execution.resumed"]},"payload":{"type":"object","properties":{"execution":{"$ref":"#/$defs/Execution"},"resumeReason":{"enum":["approval_expired"]}},"required":["execution"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["execution.running"]},"payload":{"type":"object","properties":{"executionId":{"type":"string","minLength":1},"status":{"const":"running"}},"required":["executionId","status"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["execution.cancel_requested"]},"payload":{"type":"object","properties":{"executionId":{"type":"string","minLength":1},"cancelRequestedAt":{"type":"string","format":"date-time"}},"required":["executionId","cancelRequestedAt"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["execution.completed"]},"payload":{"oneOf":[{"type":"object","properties":{"executionId":{"type":"string","minLength":1},"status":{"const":"completed"},"error":{"type":["string","null"]}},"required":["executionId","status","error"],"additionalProperties":false},{"type":"object","properties":{"executionId":{"type":"string","minLength":1},"status":{"const":"completed"},"accessLost":{"const":true}},"required":["executionId","status","accessLost"],"additionalProperties":false}]}},"required":["type","payload"]},{"properties":{"type":{"enum":["execution.failed","execution.cancelled"]},"payload":{"type":"object","properties":{"executionId":{"type":"string","minLength":1},"status":{"enum":["failed","cancelled"]},"error":{"type":["string","null"]}},"required":["executionId","status","error"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["approval.requested"]},"payload":{"type":"object","properties":{"proposal":{"$ref":"#/$defs/Proposal"}},"required":["proposal"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["approval.decided"]},"payload":{"type":"object","properties":{"proposal":{"$ref":"#/$defs/Proposal"},"requestId":{"type":"string","minLength":1},"decisionMessage":{"$ref":"#/$defs/Message"}},"required":["proposal","requestId","decisionMessage"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["approval.action_started"]},"payload":{"type":"object","properties":{"proposalId":{"type":"string","minLength":1},"actionStatus":{"const":"running"}},"required":["proposalId","actionStatus"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["approval.action_succeeded"]},"payload":{"type":"object","properties":{"proposal":{"oneOf":[{"$ref":"#/$defs/Proposal"},{"$ref":"#/$defs/MinimalReceipt"}]}},"required":["proposal"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["approval.action_failed","approval.action_skipped"]},"payload":{"type":"object","properties":{"proposal":{"$ref":"#/$defs/Proposal"}},"required":["proposal"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["message.created"]},"payload":{"type":"object","properties":{"message":{"$ref":"#/$defs/Message"}},"required":["message"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["activity.started"]},"payload":{"type":"object","properties":{"id":{"type":"string","minLength":1},"title":{"type":"string"},"toolName":{"type":"string"},"status":{"const":"running"}},"required":["id","title","toolName","status"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["activity.finished"]},"payload":{"type":"object","properties":{"id":{"type":"string","minLength":1},"toolName":{"type":"string"},"status":{"enum":["completed","failed"]},"code":{"type":"string"}},"required":["id","status"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["artifact.created"]},"payload":{"type":"object","properties":{"artifact":{"$ref":"#/$defs/ArtifactPresentation"}},"required":["artifact"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["proposal.invalidated"]},"payload":{"type":"object","properties":{"proposalId":{"type":"string","minLength":1},"status":{"const":"invalidated"},"code":{"const":"execution_stopped"}},"required":["proposalId","status","code"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"enum":["proposal.proposed","proposal.decided","proposal.succeeded","proposal.failed","proposal.skipped","proposal.approved","proposal.rejected","proposal.expired"]},"payload":{"type":"object","properties":{"proposalId":{"type":"string","minLength":1},"operation":{"$ref":"#/$defs/Operation"},"status":{"$ref":"#/$defs/ProposalStatus"},"channelId":{"type":"string","minLength":1},"code":{"type":"string"}},"required":["proposalId","operation","status"],"additionalProperties":false}},"required":["type","payload"]},{"properties":{"type":{"const":"context.activated"},"payload":{"type":"object","properties":{"conversationId":{"type":"string","minLength":1},"previousConversationId":{"type":"string","minLength":1}},"required":["conversationId","previousConversationId"],"additionalProperties":false}},"required":["type","payload"]}]},
  "Agent": {"type":"object","properties":{"id":{"type":"string","minLength":1},"userId":{"type":"string","minLength":1},"activeConversationId":{"type":"string","minLength":1},"userPrompt":{"type":"string"},"promptVersion":{"type":"integer","minimum":1},"contextGeneration":{"type":"integer","minimum":1},"createdAt":{"type":"string","format":"date-time"},"updatedAt":{"type":"string","format":"date-time"},"contextStatus":{"enum":["available","restricted"]}},"required":["id","userId","activeConversationId","userPrompt","promptVersion","contextGeneration","createdAt","updatedAt","contextStatus"],"additionalProperties":false},
  "RunningActivity": {"type":"object","properties":{"id":{"type":"string","minLength":1},"toolName":{"type":"string"},"title":{"type":"string"},"status":{"const":"running"}},"required":["id","toolName","title","status"],"additionalProperties":false},
  "AgentState": {"type":"object","properties":{"agentId":{"type":"string","minLength":1},"conversationId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"epoch":{"type":"string","minLength":1},"revision":{"type":"integer","minimum":1},"phase":{"enum":["idle","queued","running","tool_running","waiting_approval","cancelling","restricted","error"]},"queueCount":{"type":"integer","minimum":0},"activeExecutionId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"waitingRequestId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"runningActivity":{"anyOf":[{"$ref":"#/$defs/RunningActivity"},{"type":"null"}]},"lastError":{"enum":["access_revoked","execution_failed","interrupted"]}},"required":["agentId","conversationId","epoch","revision","phase","queueCount","activeExecutionId","waitingRequestId","runningActivity"],"additionalProperties":false},
  "AgentStatusEvent": {"type":"object","properties":{"id":{"type":"integer","minimum":1},"type":{"const":"agent.status"},"payload":{"$ref":"#/$defs/AgentState"},"createdAt":{"type":"string","format":"date-time"}},"required":["id","type","payload","createdAt"],"additionalProperties":false},
  "AgentEventPage": {"type":"object","properties":{"status":{"$ref":"#/$defs/AgentState"},"events":{"type":"array","items":{"$ref":"#/$defs/AgentStatusEvent"}},"nextEventId":{"type":"integer","minimum":0},"hasMore":{"type":"boolean"}},"required":["status","events","nextEventId","hasMore"],"additionalProperties":false},
  "PersonalPromptRequest": {"type":"object","properties":{"prompt":{"type":"string","maxLength":20000},"expectedVersion":{"type":"integer","minimum":1}},"required":["prompt","expectedVersion"],"additionalProperties":false},
  "AgentMessageReceipt": {"type":"object","properties":{"agent":{"$ref":"#/$defs/Agent"},"conversation":{"$ref":"#/$defs/Conversation"},"execution":{"$ref":"#/$defs/Execution"},"message":{"$ref":"#/$defs/Message"},"reused":{"type":"boolean"},"state":{"$ref":"#/$defs/AgentState"}},"required":["agent","conversation","execution","message","reused","state"],"additionalProperties":false},
  "ContextRequest": {"type":"object","properties":{"requestId":{"type":"string","minLength":1,"maxLength":128},"expectedConversationId":{"type":"string","minLength":1}},"required":["expectedConversationId"],"additionalProperties":false},
  "SaveRequest": {"type":"object","properties":{"requestId":{"type":"string","minLength":1,"maxLength":128},"expectedConversationId":{"type":"string","minLength":1},"name":{"type":"string","maxLength":240}},"required":["expectedConversationId"],"additionalProperties":false},
  "SnapshotMetadata": {"type":"object","properties":{"id":{"type":"string","pattern":"^asnap_[0-9a-f-]{36}$"},"name":{"type":"string"},"createdAt":{"type":"string","format":"date-time"},"available":{"type":"boolean"},"status":{"enum":["available","restricted"]},"fileCount":{"type":"integer","minimum":0},"bytes":{"type":"integer","minimum":0},"readOnly":{"const":true}},"required":["id","name","createdAt","available","status","fileCount","bytes","readOnly"],"additionalProperties":false},
  "SnapshotList": {"type":"object","properties":{"items":{"type":"array","items":{"$ref":"#/$defs/SnapshotMetadata"}},"hasMore":{"type":"boolean"},"nextCursor":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]}},"required":["items","hasMore","nextCursor"],"additionalProperties":false},
  "SnapshotListQuery": {"type":"object","properties":{"after":{"type":"string"},"limit":{"type":"integer","minimum":1,"maximum":100}},"required":[],"additionalProperties":false},
  "SaveReceipt": {"type":"object","properties":{"snapshot":{"$ref":"#/$defs/SnapshotMetadata"},"conversation":{"$ref":"#/$defs/Conversation"},"agent":{"$ref":"#/$defs/Agent"},"reused":{"type":"boolean"},"state":{"$ref":"#/$defs/AgentState"}},"required":["snapshot","conversation","agent","reused","state"],"additionalProperties":false},
  "ClearReceipt": {"type":"object","properties":{"conversation":{"$ref":"#/$defs/Conversation"},"agent":{"$ref":"#/$defs/Agent"},"reused":{"type":"boolean"},"state":{"$ref":"#/$defs/AgentState"}},"required":["conversation","agent","reused","state"],"additionalProperties":false},
  "RestoreReceipt": {"type":"object","properties":{"snapshot":{"$ref":"#/$defs/SnapshotMetadata"},"conversation":{"$ref":"#/$defs/Conversation"},"agent":{"$ref":"#/$defs/Agent"},"reused":{"type":"boolean"},"state":{"$ref":"#/$defs/AgentState"},"safetySnapshotId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]}},"required":["snapshot","conversation","agent","reused","state","safetySnapshotId"],"additionalProperties":false},
  "FileManifestEntry": {"oneOf":[{"type":"object","properties":{"path":{"type":"string","minLength":1},"type":{"const":"directory"}},"required":["path","type"],"additionalProperties":false},{"type":"object","properties":{"path":{"type":"string","minLength":1},"type":{"const":"file"},"bytes":{"type":"integer","minimum":0},"sha256":{"type":"string","pattern":"^[0-9a-f]{64}$"}},"required":["path","type","bytes","sha256"],"additionalProperties":false}]},
  "SnapshotMessage": {"type":"object","properties":{"id":{"type":"string","minLength":1},"seq":{"type":"integer","minimum":1},"role":{"enum":["user","assistant","system"]},"text":{"type":"string"},"status":{"const":"completed"},"kind":{"enum":["text","approval_decision"]},"createdAt":{"type":"string","format":"date-time"}},"required":["id","seq","role","text","status","kind","createdAt"],"additionalProperties":false},
  "SnapshotActivity": {"type":"object","properties":{"toolName":{"enum":["get_brief","read_item","read_file","write_file","list_files","present_file","web_search"]},"title":{"type":"string"},"status":{"const":"completed"},"args":{"type":"object","additionalProperties":{"$ref":"#/$defs/JsonValue"}},"result":{"type":"object","additionalProperties":{"$ref":"#/$defs/JsonValue"}},"createdAt":{"type":"string","format":"date-time"},"finishedAt":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]}},"required":["toolName","title","status","args","result","createdAt","finishedAt"],"additionalProperties":false},
  "SnapshotAuditReceipt": {"type":"object","properties":{"id":{"type":"string","minLength":1},"operation":{"$ref":"#/$defs/Operation"},"summary":{"anyOf":[{"type":"string"},{"type":"null"}]},"status":{"$ref":"#/$defs/ProposalStatus"},"decision":{"$ref":"#/$defs/NullableDecision"},"actionStatus":{"$ref":"#/$defs/ActionStatus"},"result":{"anyOf":[{"$ref":"#/$defs/ActionResult"},{"$ref":"#/$defs/LegacyProposalResult"},{"type":"null"}]},"createdAt":{"type":"string","format":"date-time"},"decidedAt":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]},"appliedAt":{"anyOf":[{"type":"string","format":"date-time"},{"type":"null"}]},"readOnly":{"const":true}},"required":["id","operation","summary","status","decision","actionStatus","result","createdAt","decidedAt","appliedAt","readOnly"],"additionalProperties":false},
  "SnapshotTranscript": {"type":"object","properties":{"role":{"enum":["user","assistant","toolResult"]},"content":{"type":"array","items":{"type":"object","properties":{"type":{"const":"text"},"text":{"type":"string"}},"required":["type","text"],"additionalProperties":false}}},"required":["role","content"],"additionalProperties":false},
  "SnapshotOrigin": {"type":"object","properties":{"snapshotId":{"type":"string","minLength":1},"eventHighWater":{"type":"integer","minimum":0}},"required":["snapshotId","eventHighWater"],"additionalProperties":false},
  "SnapshotArtifact": {"type":"object","properties":{"id":{"type":"string","minLength":1},"path":{"type":"string","minLength":1},"name":{"type":"string"},"mime":{"type":"string"},"bytes":{"type":"integer","minimum":0},"createdAt":{"type":"string","format":"date-time"}},"required":["id","path","name","mime","bytes","createdAt"],"additionalProperties":false},
  "SnapshotDetail": {"type":"object","properties":{"id":{"type":"string","pattern":"^asnap_[0-9a-f-]{36}$"},"name":{"type":"string"},"createdAt":{"type":"string","format":"date-time"},"available":{"type":"boolean"},"status":{"enum":["available","restricted"]},"fileCount":{"type":"integer","minimum":0},"bytes":{"type":"integer","minimum":0},"readOnly":{"const":true},"files":{"type":"array","items":{"$ref":"#/$defs/FileManifestEntry"}},"version":{"const":1},"messages":{"type":"array","items":{"$ref":"#/$defs/SnapshotMessage"}},"activities":{"type":"array","items":{"$ref":"#/$defs/SnapshotActivity"}},"auditReceipts":{"type":"array","items":{"$ref":"#/$defs/SnapshotAuditReceipt"}},"transcript":{"type":"array","items":{"$ref":"#/$defs/SnapshotTranscript"}},"origins":{"type":"array","items":{"$ref":"#/$defs/SnapshotOrigin"}},"eventHighWater":{"type":"integer","minimum":0},"artifacts":{"type":"array","items":{"$ref":"#/$defs/SnapshotArtifact"}}},"required":["id","name","createdAt","available","status","fileCount","bytes","readOnly","files","version","messages","activities","auditReceipts","transcript","origins","eventHighWater","artifacts"],"additionalProperties":false},
  "ContextData": {"type":"object","properties":{"protocolVersion":{"const":3},"capabilities":{"type":"object","properties":{"approvalContinuation":{"const":true},"askPromptEditable":{"const":true},"persistentAgent":{"const":true},"contextSnapshots":{"const":true},"messageSegments":{"const":true}},"required":["approvalContinuation","askPromptEditable","persistentAgent","contextSnapshots","messageSegments"],"additionalProperties":false},"conversation":{"$ref":"#/$defs/Conversation"},"messages":{"type":"array","items":{"$ref":"#/$defs/Message"}},"events":{"type":"array","items":{"$ref":"#/$defs/Event"}},"executions":{"type":"array","items":{"$ref":"#/$defs/Execution"}},"activities":{"type":"array","items":{"$ref":"#/$defs/Activity"}},"proposals":{"type":"array","items":{"$ref":"#/$defs/Proposal"}},"artifacts":{"type":"array","items":{"$ref":"#/$defs/Artifact"}},"nextEventId":{"type":"integer","minimum":0},"nextMessageSeq":{"type":"integer","minimum":0},"nextExecutionCursor":{"type":"integer","minimum":0},"nextActivityCursor":{"type":"integer","minimum":0},"nextProposalCursor":{"type":"integer","minimum":0},"nextArtifactCursor":{"type":"integer","minimum":0},"hasMore":{"type":"object","properties":{"messages":{"type":"boolean"},"events":{"type":"boolean"},"executions":{"type":"boolean"},"activities":{"type":"boolean"},"proposals":{"type":"boolean"},"artifacts":{"type":"boolean"}},"required":["messages","events","executions","activities","proposals","artifacts"],"additionalProperties":false}},"required":["protocolVersion","capabilities","conversation","messages","events","executions","activities","proposals","artifacts","nextEventId","nextMessageSeq","nextExecutionCursor","nextActivityCursor","nextProposalCursor","nextArtifactCursor","hasMore"],"additionalProperties":false},
  "ContextSnapshot": {"type":"object","properties":{"protocolVersion":{"const":3},"capabilities":{"type":"object","properties":{"approvalContinuation":{"const":true},"askPromptEditable":{"const":true},"persistentAgent":{"const":true},"contextSnapshots":{"const":true},"messageSegments":{"const":true}},"required":["approvalContinuation","askPromptEditable","persistentAgent","contextSnapshots","messageSegments"],"additionalProperties":false},"conversation":{"$ref":"#/$defs/Conversation"},"messages":{"type":"array","items":{"$ref":"#/$defs/Message"}},"events":{"type":"array","items":{"$ref":"#/$defs/Event"}},"executions":{"type":"array","items":{"$ref":"#/$defs/Execution"}},"activities":{"type":"array","items":{"$ref":"#/$defs/Activity"}},"proposals":{"type":"array","items":{"$ref":"#/$defs/Proposal"}},"artifacts":{"type":"array","items":{"$ref":"#/$defs/Artifact"}},"nextEventId":{"type":"integer","minimum":0},"nextMessageSeq":{"type":"integer","minimum":0},"nextExecutionCursor":{"type":"integer","minimum":0},"nextActivityCursor":{"type":"integer","minimum":0},"nextProposalCursor":{"type":"integer","minimum":0},"nextArtifactCursor":{"type":"integer","minimum":0},"hasMore":{"type":"object","properties":{"messages":{"type":"boolean"},"events":{"type":"boolean"},"executions":{"type":"boolean"},"activities":{"type":"boolean"},"proposals":{"type":"boolean"},"artifacts":{"type":"boolean"}},"required":["messages","events","executions","activities","proposals","artifacts"],"additionalProperties":false},"state":{"$ref":"#/$defs/AgentState"}},"required":["protocolVersion","capabilities","conversation","messages","events","executions","activities","proposals","artifacts","nextEventId","nextMessageSeq","nextExecutionCursor","nextActivityCursor","nextProposalCursor","nextArtifactCursor","hasMore","state"],"additionalProperties":false},
  "AgentBootstrap": {"type":"object","properties":{"protocolVersion":{"const":3},"capabilities":{"type":"object","properties":{"approvalContinuation":{"const":true},"askPromptEditable":{"const":true},"persistentAgent":{"const":true},"contextSnapshots":{"const":true},"messageSegments":{"const":true},"personalPrompt":{"const":true}},"required":["approvalContinuation","askPromptEditable","persistentAgent","contextSnapshots","messageSegments","personalPrompt"],"additionalProperties":false},"agent":{"$ref":"#/$defs/Agent"},"state":{"$ref":"#/$defs/AgentState"},"context":{"anyOf":[{"$ref":"#/$defs/ContextData"},{"type":"null"}]}},"required":["protocolVersion","capabilities","agent","state","context"],"additionalProperties":false},
  "FixtureStep": {"type":"object","properties":{"method":{"enum":["GET","POST","PATCH"]},"path":{"type":"string"},"query":{"type":"object","additionalProperties":{"type":["string","number"]}},"headers":{"type":"object","additionalProperties":{"type":"string"}},"body":{"type":"object","additionalProperties":{"$ref":"#/$defs/JsonValue"}},"status":{"enum":[200,201,202,400,403,404,409,413,429]},"responseType":{"enum":["AgentBootstrap","Agent","AgentMessageReceipt","AgentState","AgentEventPage","SnapshotList","SnapshotDetail","SaveReceipt","ClearReceipt","RestoreReceipt","ContextSnapshot","Execution","ErrorResponse","BriefMessageReceipt","BriefContextSnapshot"]},"response":{"type":"object"}},"required":["method","path","status","responseType","response"],"additionalProperties":false,"oneOf":[{"properties":{"responseType":{"const":"AgentBootstrap"},"response":{"$ref":"#/$defs/AgentBootstrap"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"Agent"},"response":{"$ref":"#/$defs/Agent"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"AgentMessageReceipt"},"response":{"$ref":"#/$defs/AgentMessageReceipt"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"AgentState"},"response":{"$ref":"#/$defs/AgentState"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"AgentEventPage"},"response":{"$ref":"#/$defs/AgentEventPage"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"SnapshotList"},"response":{"$ref":"#/$defs/SnapshotList"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"SnapshotDetail"},"response":{"$ref":"#/$defs/SnapshotDetail"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"SaveReceipt"},"response":{"$ref":"#/$defs/SaveReceipt"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"ClearReceipt"},"response":{"$ref":"#/$defs/ClearReceipt"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"RestoreReceipt"},"response":{"$ref":"#/$defs/RestoreReceipt"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"ContextSnapshot"},"response":{"$ref":"#/$defs/ContextSnapshot"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"Execution"},"response":{"$ref":"#/$defs/Execution"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"ErrorResponse"},"response":{"$ref":"#/$defs/ErrorResponse"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"BriefMessageReceipt"},"response":{"$ref":"#/$defs/BriefMessageReceipt"}},"required":["responseType","response"]},{"properties":{"responseType":{"const":"BriefContextSnapshot"},"response":{"$ref":"#/$defs/BriefContextSnapshot"}},"required":["responseType","response"]}]},
  "FixtureCase": {"type":"object","properties":{"id":{"type":"string","minLength":1},"description":{"type":"string"},"steps":{"type":"array","items":{"$ref":"#/$defs/FixtureStep"}}},"required":["id","description","steps"],"additionalProperties":false},
  "FixtureBundle": {"type":"object","properties":{"fixtureVersion":{"const":1},"protocolVersion":{"const":3},"provenance":{"type":"object","properties":{"kind":{"const":"normative-synthetic"},"productionObserved":{"const":false},"realModelCalls":{"const":false},"description":{"type":"string"}},"required":["kind","productionObserved","realModelCalls","description"],"additionalProperties":false},"cases":{"type":"array","items":{"$ref":"#/$defs/FixtureCase"}}},"required":["fixtureVersion","protocolVersion","provenance","cases"],"additionalProperties":false},
  "BriefMessageReceipt": {"type":"object","properties":{"agent":{"$ref":"#/$defs/Agent"},"conversation":{"$ref":"#/$defs/Conversation"},"execution":{"$ref":"#/$defs/Execution"},"message":{"$ref":"#/$defs/Message"},"reused":{"type":"boolean"}},"required":["agent","conversation","execution","message","reused"],"additionalProperties":false},
  "BriefMessage": {"type":"object","properties":{"id":{"type":"string","minLength":1},"conversationId":{"type":"string","minLength":1},"executionId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"seq":{"type":"integer","minimum":1},"role":{"enum":["user","assistant","system"]},"text":{"type":"string"},"status":{"enum":["completed"]},"createdAt":{"type":"string","format":"date-time"},"kind":{"enum":["text","approval_decision"]},"proposalId":{"anyOf":[{"type":"string","minLength":1},{"type":"null"}]},"decision":{"$ref":"#/$defs/NullableDecision"},"segmentSeq":{"anyOf":[{"type":"integer","minimum":0},{"type":"null"}]},"isFinal":{"type":["integer","null"],"enum":[null,0,1]},"message":{"type":"string"}},"required":["id","conversationId","executionId","seq","role","text","status","createdAt","kind","proposalId","decision","segmentSeq","isFinal","message"],"additionalProperties":false,"allOf":[{"if":{"properties":{"kind":{"const":"approval_decision"}},"required":["kind"]},"then":{"properties":{"role":{"const":"user"},"proposalId":{"type":"string","minLength":1},"decision":{"$ref":"#/$defs/Decision"},"text":{"enum":["同意","拒绝"]}}}}]},
  "BriefContextSnapshot": {"type":"object","properties":{"protocolVersion":{"const":3},"capabilities":{"type":"object","properties":{"approvalContinuation":{"const":true},"askPromptEditable":{"const":true},"persistentAgent":{"const":true},"contextSnapshots":{"const":true},"messageSegments":{"const":true}},"required":["approvalContinuation","askPromptEditable","persistentAgent","contextSnapshots","messageSegments"],"additionalProperties":false},"conversation":{"$ref":"#/$defs/Conversation"},"messages":{"type":"array","items":{"$ref":"#/$defs/Message"}},"events":{"type":"array","items":{"$ref":"#/$defs/Event"}},"executions":{"type":"array","items":{"$ref":"#/$defs/Execution"}},"activities":{"type":"array","items":{"$ref":"#/$defs/Activity"}},"proposals":{"type":"array","items":{"$ref":"#/$defs/Proposal"}},"artifacts":{"type":"array","items":{"$ref":"#/$defs/Artifact"}},"nextEventId":{"type":"integer","minimum":0},"nextMessageSeq":{"type":"integer","minimum":0},"nextExecutionCursor":{"type":"integer","minimum":0},"nextActivityCursor":{"type":"integer","minimum":0},"nextProposalCursor":{"type":"integer","minimum":0},"nextArtifactCursor":{"type":"integer","minimum":0},"hasMore":{"type":"object","properties":{"messages":{"type":"boolean"},"events":{"type":"boolean"},"executions":{"type":"boolean"},"activities":{"type":"boolean"},"proposals":{"type":"boolean"},"artifacts":{"type":"boolean"}},"required":["messages","events","executions","activities","proposals","artifacts"],"additionalProperties":false},"state":{"$ref":"#/$defs/AgentState"},"items":{"type":"array","items":{"$ref":"#/$defs/BriefMessage"}}},"required":["protocolVersion","capabilities","conversation","messages","events","executions","activities","proposals","artifacts","nextEventId","nextMessageSeq","nextExecutionCursor","nextActivityCursor","nextProposalCursor","nextArtifactCursor","hasMore","state","items"],"additionalProperties":false},
  "ContextQuery": {"type":"object","properties":{"after":{"type":"integer","minimum":0},"messageAfter":{"type":"integer","minimum":0},"executionAfter":{"type":"integer","minimum":0},"activityAfter":{"type":"integer","minimum":0},"proposalAfter":{"type":"integer","minimum":0},"artifactAfter":{"type":"integer","minimum":0},"limit":{"type":"integer","minimum":1,"maximum":100}},"additionalProperties":false},
  "AgentEventQuery": {"type":"object","properties":{"after":{"type":"integer","minimum":0},"limit":{"type":"integer","minimum":1,"maximum":100}},"additionalProperties":false}
}
"""#
}
