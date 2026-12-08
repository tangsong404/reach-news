import Foundation

/// Extensible JSON only at the documented public preview/event boundary, never rendered as raw tool logs.
indirect enum AskValue: Codable, Equatable, Hashable {
    case object([String: AskValue]), array([AskValue]), string(String), number(Double), bool(Bool), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode([String: AskValue].self) { self = .object(v) }
        else { self = .array(try c.decode([AskValue].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .object(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    subscript(_ key: String) -> AskValue { if case .object(let v) = self { return v[key] ?? .null }; return .null }
    var string: String? { if case .string(let v) = self { return v }; return nil }
    var bool: Bool? { if case .bool(let v) = self { return v }; return nil }
    var array: [AskValue] { if case .array(let v) = self { return v }; return [] }
    var object: [String: AskValue] { if case .object(let v) = self { return v }; return [:] }
    /// Callers select explicit public fields before formatting; never pass arbitrary tool payloads.
    var displayText: String {
        switch self {
        case .string(let v): return v
        case .number(let v): return v.rounded() == v ? String(format: "%.0f", v) : String(v)
        case .bool(let v): return v ? "true" : "false"
        case .array(let v): return v.map(\.displayText).joined(separator: ", ")
        case .object(let v): return v.keys.sorted().map { "\($0): \(v[$0]!.displayText)" }.joined(separator: "; ")
        case .null: return "—"
        }
    }
}

struct AskConversation: Codable, Equatable, Identifiable {
    let id: String
    let userId: String
    let briefId: String?
    var kind: String? = nil
    let createdAt: String?
    let updatedAt: String?
}
struct AskMessage: Codable, Equatable, Identifiable {
    let id: String
    let conversationId: String
    let executionId: String?
    let seq: Int
    let role: String
    let text: String
    let status: String
    let createdAt: String
    var kind: String? = nil
    var proposalId: String? = nil
    var decision: String? = nil
    /// Server-side attachments on a historical message. The server does not
    /// send these yet; rendering comes when the data exists.
    var segmentSeq: Int? = nil
    var isFinal: Int? = nil
    var attachments: [AskMessageAttachment]? = nil
}

/// A reference to a server-side attachment on a historical message.
struct AskMessageAttachment: Codable, Equatable {
    let name: String
    let mime: String
    let bytes: Int
    var thumbnailURL: String? = nil
}
struct AskExecution: Codable, Equatable, Identifiable {
    let id: String
    let conversationId: String
    let messageId: String
    let requestId: String
    var status: String
    var cancelRequestedAt: String?
    var error: String?
    let createdAt: String
    var updatedAt: String
    var leaseUntil: String? = nil
    var waitingRequestId: String? = nil
    var resumeReason: String? = nil
    var contextGeneration: Int? = nil
    var sourceBriefId: String? = nil
    var personalPromptVersion: Int? = nil
    var active: Bool { ["running", "queued", "waiting_approval"].contains(status) }
    var working: Bool { status == "running" || status == "queued" }
}
struct AskActivity: Codable, Equatable, Identifiable {
    let id: String
    let conversationId: String
    let executionId: String
    let toolName: String?
    let title: String
    let status: String
    let createdAt: String
    let finishedAt: String?
    let result: AskValue?
}
struct AskProposal: Codable, Equatable, Hashable, Identifiable {
    let id: String
    let conversationId: String
    let executionId: String
    let operation: String
    let payload: AskValue
    var status: String
    var result: AskValue?
    let preview: AskValue?
    let expiresAt: String
    let createdAt: String
    let decidedAt: String?
    var toolCallId: String? = nil
    var summary: String? = nil
    var target: AskApprovalTarget? = nil
    var effects: [String]? = nil
    var warnings: [AskApprovalWarning]? = nil
    var version: Int? = nil
    var decision: String? = nil
    var actionStatus: String? = nil
    var appliedAt: String? = nil
    var isV2: Bool { toolCallId?.isEmpty == false && version != nil }
    var v2Result: AskActionResult? {
        guard isV2, let result, let data = try? JSONEncoder().encode(result) else { return nil }
        return try? JSONDecoder().decode(AskActionResult.self, from: data)
    }
    func actionable(at date: Date = Date()) -> Bool {
        status == "pending" && (JSONDate.parse(expiresAt).map { $0 > date } ?? false)
    }
    var businessSucceeded: Bool {
        isV2 && actionStatus == "succeeded" && v2Result?.status == "succeeded" && v2Result?.decision == "approve"
            && v2Result?.result?.channelId.isEmpty == false
    }
}
struct AskArtifact: Codable, Equatable, Identifiable {
    let id: String
    let conversationId: String
    let executionId: String?
    let name: String
    let mime: String
    let bytes: Int
    let createdAt: String
}
struct AskEvent: Codable, Equatable, Identifiable {
    let id: Int
    let conversationId: String
    let executionId: String?
    let type: String
    let payload: AskValue
    let createdAt: String
}
struct AskPageFlags: Codable, Equatable {
    let messages: Bool
    let events: Bool
    let executions: Bool
    let activities: Bool
    let proposals: Bool
    let artifacts: Bool
    var any: Bool { messages || events || executions || activities || proposals || artifacts }
}
struct AskCursors: Equatable {
    var after = 0
    var messageAfter = 0
    var executionAfter = 0
    var activityAfter = 0
    var proposalAfter = 0
    var artifactAfter = 0
    var query: [URLQueryItem] {
        [URLQueryItem(name: "after", value: String(after)),
         URLQueryItem(name: "messageAfter", value: String(messageAfter)),
         URLQueryItem(name: "executionAfter", value: String(executionAfter)),
         URLQueryItem(name: "activityAfter", value: String(activityAfter)),
         URLQueryItem(name: "proposalAfter", value: String(proposalAfter)),
         URLQueryItem(name: "artifactAfter", value: String(artifactAfter)),
         URLQueryItem(name: "limit", value: "100")]
    }
}
struct AskSnapshot: Decodable {
    var protocolVersion: Int? = nil
    var capabilities: AskCapabilities? = nil
    let conversation: AskConversation
    var messages: [AskMessage]
    var executions: [AskExecution]
    var activities: [AskActivity]
    var proposals: [AskProposal]
    var artifacts: [AskArtifact]
    var events: [AskEvent]
    let nextEventId: Int
    let nextMessageSeq: Int
    let nextExecutionCursor: Int
    let nextActivityCursor: Int
    let nextProposalCursor: Int
    let nextArtifactCursor: Int
    let hasMore: AskPageFlags
    var state: AskAgentState? = nil
    var supportsApprovalV2: Bool { [2, 3].contains(protocolVersion ?? 0) && capabilities?.approvalContinuation == true }
    var cursors: AskCursors {
        AskCursors(after: nextEventId, messageAfter: nextMessageSeq, executionAfter: nextExecutionCursor,
                   activityAfter: nextActivityCursor, proposalAfter: nextProposalCursor, artifactAfter: nextArtifactCursor)
    }
}
struct AskAcceptedMessage: Decodable {
    let conversation: AskConversation
    let message: AskMessage
    let execution: AskExecution
    let reused: Bool
}
struct AskPendingMessage: Identifiable, Codable, Equatable {
    let id: String // Stable requestId; retry always uses this ID and this exact text.
    let text: String
    var sourceBriefId: String? = nil
    var expectedConversationId: String? = nil
    var composerDraft: String? = nil // Only local draft clearing; never sent as a wire field.
    var unknown = false
    /// Images processed for this message. Old journal entries have no key
    /// and decode as an empty array.
    var attachments: [AskPendingAttachment] = []

    /// Returns a copy with one attachment's status (and server id) updated.
    func updatingAttachment(_ id: String, status: AskPendingAttachment.Status, serverID: String? = nil) -> AskPendingMessage {
        var copy = self
        copy.attachments = attachments.map { attachment in
            guard attachment.id == id else { return attachment }
            var updated = attachment
            updated.status = status
            if let serverID { updated.serverID = serverID }
            return updated
        }
        return copy
    }
}

extension AskPendingMessage {
    /// Old journal entries predate `attachments` (and some predate
    /// `unknown`): both keys are optional on decode so a stored entry
    /// never fails to load. The memberwise init is preserved because
    /// this lives in an extension, not in the struct body.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        text = try container.decode(String.self, forKey: .text)
        sourceBriefId = try container.decodeIfPresent(String.self, forKey: .sourceBriefId)
        expectedConversationId = try container.decodeIfPresent(String.self, forKey: .expectedConversationId)
        composerDraft = try container.decodeIfPresent(String.self, forKey: .composerDraft)
        unknown = try container.decodeIfPresent(Bool.self, forKey: .unknown) ?? false
        attachments = try container.decodeIfPresent([AskPendingAttachment].self, forKey: .attachments) ?? []
    }
}

/// A locally processed image waiting to be uploaded with its message. The
/// file lives under Caches/AskAttachments/<requestId>/<id>.jpg and is
/// referenced by relative path, so the journal entry stays small and the
/// file survives an app restart. Caches is not guaranteed, so a missing
/// file is treated as a failed attachment on retry.
struct AskPendingAttachment: Codable, Equatable, Identifiable {
    enum Status: String, Codable {
        case ready
        case uploading
        case uploaded
        case failed
    }

    let id: String
    let relativePath: String
    let mimeType: String
    let bytes: Int
    var status: Status
    var serverID: String? = nil

    var fileURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(relativePath)
    }
}

enum AskClientError: Error, Equatable {
    case unavailable, unauthorized, inaccessible, transport, protocolMismatch, invalidInput, tooLarge
    case server(String)
    var messageKey: String {
        switch self {
        case .unauthorized: return "error.unauthorized"
        case .inaccessible: return "ask.private.inaccessible"
        case .invalidInput: return "ask.private.invalidInput"
        case .tooLarge: return "ask.private.tooLarge"
        case .protocolMismatch, .unavailable: return "ask.private.unavailable"
        case .transport: return "error.offline"
        case .server(let code):
            switch code {
            case "queue_full": return "ask.private.queueFull"
            case "request_id_conflict": return "ask.private.requestConflict"
            default: return "ask.private.requestFailed"
            }
        }
    }
}
