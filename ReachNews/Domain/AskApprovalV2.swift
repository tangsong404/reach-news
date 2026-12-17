import Foundation

struct AskCapabilities: Codable, Equatable {
    let approvalContinuation: Bool
    let askPromptEditable: Bool
    /// Attachment support. Absent means unsupported: the plus button stays
    /// hidden and no attachment field is ever sent.
    /// No default value here on purpose: on this toolchain a defaulted
    /// `let` is never read from the payload by the synthesised decoder
    /// and cannot be assigned by a hand-written init either, so the
    /// default lives on the inits' parameters instead.
    let attachments: AskAttachmentCapability?
    var persistentAgent: Bool? = nil
    var contextSnapshots: Bool? = nil
    var messageSegments: Bool? = nil

    init(approvalContinuation: Bool, askPromptEditable: Bool, attachments: AskAttachmentCapability? = nil) {
        self.approvalContinuation = approvalContinuation
        self.askPromptEditable = askPromptEditable
        self.attachments = attachments
    }

    /// Explicit decode: the synthesised decoder does not populate
    /// `attachments` from a present key on this toolchain (proven by
    /// testAttachmentsCapabilityDecodesFromFixtureJSON), so read every
    /// key by hand. This lives in the struct body, not an extension:
    /// an extension init cannot assign a `let` that already carries a
    /// default value.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        approvalContinuation = try container.decode(Bool.self, forKey: .approvalContinuation)
        askPromptEditable = try container.decode(Bool.self, forKey: .askPromptEditable)
        attachments = try container.decodeIfPresent(AskAttachmentCapability.self, forKey: .attachments)
        persistentAgent = try container.decodeIfPresent(Bool.self, forKey: .persistentAgent)
        contextSnapshots = try container.decodeIfPresent(Bool.self, forKey: .contextSnapshots)
        messageSegments = try container.decodeIfPresent(Bool.self, forKey: .messageSegments)
    }
}

/// What the server allows for attachments. Limits come from the server
/// when present; the client's constants are only a fallback.
struct AskAttachmentCapability: Codable, Equatable {
    /// Image uploads are allowed. Other kinds are never offered.
    /// No default value here, same reason as AskCapabilities.attachments:
    /// the default lives on the inits' parameters instead.
    let images: Bool
    let maxCount: Int?
    let maxBytes: Int?

    init(images: Bool = false, maxCount: Int? = nil, maxBytes: Int? = nil) {
        self.images = images
        self.maxCount = maxCount
        self.maxBytes = maxBytes
    }

    /// Explicit decode, same reason as AskCapabilities: `images` must be
    /// read from the payload, not silently left at its default.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        images = try container.decodeIfPresent(Bool.self, forKey: .images) ?? false
        maxCount = try container.decodeIfPresent(Int.self, forKey: .maxCount)
        maxBytes = try container.decodeIfPresent(Int.self, forKey: .maxBytes)
    }
}
struct AskApprovalTarget: Codable, Equatable, Hashable {
    let id: String?
    let name: String
    let kind: String
}
struct AskApprovalWarning: Codable, Equatable, Hashable {
    let code: String
    let message: String
}
struct AskActionOutput: Codable, Equatable, Hashable {
    let channelId: String
    let subscribed: Bool?
    let enabled: Bool?
    let sourceBriefId: String?
    let reused: Bool?
}
struct AskActionResult: Codable, Equatable, Hashable {
    let decision: String?
    let status: String
    let result: AskActionOutput?
    let reason: String?
    let accessLost: Bool?
}
struct AskDecisionReceipt: Decodable {
    let proposal: AskProposal
    let execution: AskExecution?
    let decisionMessage: AskMessage?
    let reused: Bool
    let code: String?
}

/// A separate allowlisted projection. Never replace a full private Proposal with this type.
struct AskMinimalReceipt: Decodable, Equatable, Identifiable {
    let id: String
    let conversationId: String
    let executionId: String
    let status: String
    let decision: String?
    let actionStatus: String
    let version: Int
    let appliedAt: String?
    let result: AskMinimalResult?
    var succeeded: Bool { actionStatus == "succeeded" && result?.status == "succeeded" && result?.decision == "approve" }
}
struct AskMinimalResult: Decodable, Equatable {
    let decision: String?
    let status: String
    let reason: String?
    let result: AskMinimalOutput?
    let accessLost: Bool
}
struct AskMinimalOutput: Decodable, Equatable {
    let channelId: String?
    let subscribed: Bool?
}

/// Exact request binding persisted before sending. Contains no preview, target or private content.
struct AskPendingDecision: Codable, Equatable, Identifiable {
    var id: String { requestId }
    let conversationId: String
    let proposalId: String
    let executionId: String
    let decision: String
    let requestId: String
    let expectedVersion: Int
}

/// Wire validation preserves required-nullable distinctions that synthesized Optional decoding loses.
/// The normal v1 private conversation can still decode, but it cannot pass the v2 gate.
enum AskV2Wire {
    static func validate(_ data: Data, kind: String) throws {
        let value = try JSONDecoder().decode(AskValue.self, from: data)
        try validate(value, kind: kind)
    }
    static func validate(_ value: AskValue, kind: String) throws {
        let keys: [String]
        switch kind {
        case "snapshot":
            keys = ["protocolVersion", "capabilities", "conversation", "messages", "events", "executions", "activities", "proposals", "artifacts", "nextEventId", "nextMessageSeq", "nextExecutionCursor", "nextActivityCursor", "nextProposalCursor", "nextArtifactCursor", "hasMore"]
        case "message": keys = ["id", "conversationId", "executionId", "seq", "role", "text", "status", "createdAt", "kind", "proposalId", "decision"]
        case "execution": keys = ["id", "conversationId", "messageId", "requestId", "status", "cancelRequestedAt", "leaseUntil", "error", "createdAt", "updatedAt", "waitingRequestId", "resumeReason"]
        case "proposal": keys = ["id", "conversationId", "executionId", "toolCallId", "operation", "payload", "preview", "summary", "target", "effects", "warnings", "version", "status", "decision", "actionStatus", "result", "expiresAt", "createdAt", "decidedAt", "appliedAt"]
        case "decision": keys = ["proposal", "execution", "decisionMessage", "reused"]
        case "messageReceipt": keys = ["conversation", "message", "execution", "reused"]
        case "minimal": keys = ["id", "conversationId", "executionId", "status", "decision", "actionStatus", "version", "appliedAt", "result"]
        case "minimalResult": keys = ["decision", "status", "reason", "result", "accessLost"]
        case "actionResult": keys = ["decision", "status", "result"]
        case "target": keys = ["id", "name", "kind"]
        case "activity": keys = ["id", "conversationId", "executionId", "toolName", "title", "status", "args", "result", "createdAt", "finishedAt"]
        case "artifact": keys = ["id", "conversationId", "executionId", "name", "mime", "bytes", "createdAt"]
        default: throw AskClientError.protocolMismatch
        }
        let object = value.object
        guard keys.allSatisfy({ object.keys.contains($0) }) else { throw AskClientError.protocolMismatch }
        let decisions = ["approve", "reject"]
        if ["proposal", "minimal", "message", "actionResult", "minimalResult"].contains(kind), value["decision"] != .null {
            guard decisions.contains(value["decision"].string ?? "") else { throw AskClientError.protocolMismatch }
        }
        if ["proposal", "minimal"].contains(kind) {
            guard ["pending", "approved", "rejected", "expired", "invalidated"].contains(value["status"].string ?? ""),
                  ["not_started", "queued", "running", "succeeded", "failed", "skipped"].contains(value["actionStatus"].string ?? "") else { throw AskClientError.protocolMismatch }
        }
        if ["actionResult", "minimalResult"].contains(kind) {
            guard ["succeeded", "failed", "skipped"].contains(value["status"].string ?? "") else { throw AskClientError.protocolMismatch }
        }
        if kind == "actionResult", value["result"] != .null {
            let output = value["result"]
            guard case .object(let fields) = output, output["channelId"].string?.isEmpty == false else { throw AskClientError.protocolMismatch }
            let names = Set(fields.keys)
            let allowed: [Set<String>] = [["channelId"], ["channelId", "reused"], ["channelId", "sourceBriefId"], ["channelId", "enabled"], ["channelId", "subscribed"]]
            guard allowed.contains(names) else { throw AskClientError.protocolMismatch }
            if names.contains("enabled") && output["enabled"].bool != false { throw AskClientError.protocolMismatch }
            if names.contains("reused") && output["reused"].bool != true { throw AskClientError.protocolMismatch }
            if names.contains("subscribed") && output["subscribed"].bool == nil { throw AskClientError.protocolMismatch }
            if names.contains("sourceBriefId") && output["sourceBriefId"].string?.isEmpty != false { throw AskClientError.protocolMismatch }
        }
        if kind == "execution" {
            guard ["queued", "running", "waiting_approval", "completed", "failed", "cancelled"].contains(value["status"].string ?? ""),
                  value["resumeReason"] == .null || ["approval_decision", "approval_expired", "approval_invalidated"].contains(value["resumeReason"].string ?? "") else { throw AskClientError.protocolMismatch }
        }
        if kind == "target" {
            guard ["channel", "follow"].contains(value["kind"].string ?? ""), value["name"].string != nil else { throw AskClientError.protocolMismatch }
        }
        if kind == "snapshot" {
            guard value["protocolVersion"] == .number(2), value["capabilities"]["approvalContinuation"].bool == true,
                  value["capabilities"].object.keys.contains("askPromptEditable"),
                  value["capabilities"]["askPromptEditable"].bool != nil else { throw AskClientError.protocolMismatch }
            try validate(value["conversation"], required: ["id", "userId", "briefId", "createdAt", "updatedAt"])
            for (field, type) in [("messages", "message"), ("executions", "execution"), ("proposals", "proposal"), ("activities", "activity"), ("artifacts", "artifact")] {
                for entity in value[field].array { try validate(entity, kind: type) }
            }
        } else if kind == "messageReceipt" {
            try validate(value["message"], kind: "message")
            try validate(value["execution"], kind: "execution")
            try validate(value["conversation"], required: ["id", "userId", "briefId", "createdAt", "updatedAt"])
        } else if kind == "decision" {
            try validate(value["proposal"], kind: "proposal")
            if value["execution"] != .null { try validate(value["execution"], kind: "execution") }
            if value["decisionMessage"] != .null { try validate(value["decisionMessage"], kind: "message") }
        } else if kind == "proposal" {
            guard let version = integer(value["version"]), version > 0 else { throw AskClientError.protocolMismatch }
            guard ["channel.create", "channel.edit", "channel.delete", "channel.subscribe", "channel.unsubscribe", "follow.create", "follow.cancel"].contains(value["operation"].string ?? "") else { throw AskClientError.protocolMismatch }
            if value["target"] != .null { try validate(value["target"], kind: "target") }
            if value["toolCallId"] != .null, value["result"] != .null { try validate(value["result"], kind: "actionResult") }
        } else if kind == "message" {
            guard integer(value["seq"]).map({ $0 > 0 }) == true,
                  ["text", "approval_decision"].contains(value["kind"].string ?? "") else { throw AskClientError.protocolMismatch }
            if value["kind"].string == "approval_decision" {
                guard value["role"].string == "user", value["proposalId"].string?.isEmpty == false,
                      ["approve", "reject"].contains(value["decision"].string ?? "") else { throw AskClientError.protocolMismatch }
            }
        } else if kind == "minimal" {
            guard Set(object.keys) == Set(keys), integer(value["version"]).map({ $0 > 0 }) == true else { throw AskClientError.protocolMismatch }
            if value["result"] != .null { try validate(value["result"], kind: "minimalResult") }
        } else if kind == "minimalResult" {
            guard Set(object.keys) == Set(keys) else { throw AskClientError.protocolMismatch }
            if value["result"] != .null {
                guard case .object(let result) = value["result"], Set(result.keys).isSubset(of: ["channelId", "subscribed"]) else { throw AskClientError.protocolMismatch }
            }
        }
    }
    static func integer(_ value: AskValue) -> Int? {
        guard case .number(let number) = value, number.isFinite, number >= 0,
              number <= 9_007_199_254_740_991, number.rounded() == number else { return nil }
        return Int(number)
    }
    private static func validate(_ value: AskValue, required: [String]) throws {
        guard required.allSatisfy({ value.object[$0] != nil && value[$0] != .null }) else { throw AskClientError.protocolMismatch }
    }
}
