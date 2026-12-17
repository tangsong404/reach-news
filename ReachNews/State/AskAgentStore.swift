import Foundation
import Observation

@MainActor
@Observable
final class AskAgentStore {
    private(set) var agent: AskAgent?
    private(set) var state: AskAgentState?
    private(set) var chat: AskConversationStore?
    private(set) var archives: [AskContextArchiveMetadata] = []
    private(set) var archiveCursor: String?
    private(set) var hasMoreArchives = false
    private(set) var errorKey: String?
    private(set) var loading = false
    private(set) var operating = false
    private(set) var available = false
    private(set) var restricted = false
    private(set) var agentEventID = 0
    private var identity: String?
    private var generation = UUID()
    private var readAccessEpoch = UUID()
    private var observationGeneration = UUID()
    @ObservationIgnored private var sceneActive = true
    @ObservationIgnored private var activationWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var observing: Task<Void, Never>?
    @ObservationIgnored private var visibleOwners = Set<UUID>()
    private let api: AskAgentServing
    private let legacy: AskServing
    private let journal: AskPendingJournal
    private let stream: AskEventStreaming?
    private var operation: PendingContextOperation?
    private let operationDirectory: URL

    init(api: AskAgentServing, legacy: AskServing, stream: AskEventStreaming? = AskURLSessionEventStream(), journal: AskPendingJournal = AskPendingJournal(), operationDirectory: URL? = nil) {
        self.api = api; self.legacy = legacy; self.stream = stream; self.journal = journal
        self.identity = api.identity
        self.operationDirectory = operationDirectory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("AgentOperations", isDirectory: true)
        if let identity, let data = try? Data(contentsOf: self.operationDirectory.appendingPathComponent(identity + ".json")) {
            operation = try? JSONDecoder().decode(PendingContextOperation.self, from: data)
        }
    }
    deinit { observing?.cancel() }
    var isObservingStatus: Bool { observing != nil }
    var busy: Bool { ["queued", "running", "tool_running", "waiting_approval", "cancelling"].contains(state?.phase ?? "") || chat?.hasWork == true }
    var canManage: Bool {
        available && agent != nil && !busy && !operating && !loading
            && chat?.sendingIDs.isEmpty != false && chat?.pending.isEmpty != false
    }

    func activate() async {
        guard checkIdentity() else { return }
        if loading {
            await withCheckedContinuation { activationWaiters.append($0) }
            guard checkIdentity(), !Task.isCancelled else { return }
            if errorKey == nil && (!available || (!restricted && chat?.conversation == nil)) { await activate() }
            return
        }
        loading = true; errorKey = nil
        let scope = generation
        let observationScope = observationGeneration
        defer {
            if generation == scope { loading = false }
            let waiters = activationWaiters; activationWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }
        do {
            let bootstrap = try await api.bootstrap()
            guard valid(scope), !Task.isCancelled else { return }
            guard bootstrap.protocolVersion == 3, bootstrap.supported else { throw AskClientError.protocolMismatch }
            guard accept(bootstrap.agent, state: bootstrap.state) else { return }
            available = true; errorKey = nil
            restricted = bootstrap.context == nil || bootstrap.agent.contextStatus == "restricted" || state?.phase == "restricted" || state?.lastError == "access_revoked"
            if restricted {
                chat?.invalidateActiveContext(); chat = nil
            } else {
                bindChat(conversationID: bootstrap.agent.activeConversationId)
                await chat?.refresh()
            }
            guard valid(scope), !Task.isCancelled, observationGeneration == observationScope, sceneActive else { return }
            beginObservation()
        } catch {
            guard valid(scope), !Task.isCancelled, !(error is CancellationError) else { return }
            errorKey = key(error)
            if error as? AskClientError == .protocolMismatch { available = false }
        }
    }

    private func bindChat(conversationID: String) {
        guard let agent else { return }
        if chat?.conversation?.id == conversationID { return }
        chat?.suspendObservation(); chat?.closeFile()
        // The bridge is fixed to this context. Delayed reads cannot rebind the active Agent.
        let bridge = AskAgentConversationBridge(agentAPI: api, legacy: legacy, conversationID: conversationID)
        chat = AskConversationStore(briefID: "agent-v3:" + agent.id, api: bridge, stream: stream, journal: journal, isAgentContext: true, boundConversationID: conversationID)
    }

    @discardableResult
    private func accept(_ incoming: AskAgent, state incomingState: AskAgentState) -> Bool {
        guard incoming.userId == agent?.userId || agent == nil else { return false }
        guard incomingState.agentId == incoming.id,
              incomingState.epoch == incoming.id + ":" + String(incoming.contextGeneration),
              incomingState.conversationId == nil || incomingState.conversationId == incoming.activeConversationId else { return false }
        if let state, incomingState.revision < state.revision { return false }
        let changed = agent?.activeConversationId != incoming.activeConversationId || agent?.contextGeneration != incoming.contextGeneration
        if changed { chat?.retireForContextChange(); chat = nil; agentEventID = 0 }
        if let current = agent, current.id == incoming.id, current.promptVersion > incoming.promptVersion {
            // Prompt versions are independent of the status revision. A delayed
            // bootstrap can carry a current context but an older personal prompt.
            agent = AskAgent(id: incoming.id, userId: incoming.userId, activeConversationId: incoming.activeConversationId,
                             userPrompt: current.userPrompt, promptVersion: current.promptVersion,
                             contextGeneration: incoming.contextGeneration, createdAt: incoming.createdAt,
                             updatedAt: max(current.updatedAt, incoming.updatedAt), contextStatus: incoming.contextStatus)
        } else { agent = incoming }
        acceptState(incomingState)
        return true
    }
    @discardableResult
    private func acceptState(_ incoming: AskAgentState) -> Bool {
        guard let agent, incoming.agentId == agent.id,
              incoming.epoch == agent.id + ":" + String(agent.contextGeneration),
              state == nil || incoming.revision >= state!.revision else { return false }
        let revoked = incoming.phase == "restricted" || incoming.lastError == "access_revoked"
        if revoked && (!restricted || state?.revision != incoming.revision) { readAccessEpoch = UUID() }
        state = incoming
        if revoked {
            restricted = true; chat?.invalidateActiveContext(); chat = nil
        }
        return true
    }

    /// The same strict public DTO boundary applies to SSE and JSON polling.
    /// Reject a bad frame before touching state or its independent replay cursor.
    @discardableResult
    func consumeStatusFrame(_ frame: AskStreamFrame) async throws -> Bool {
        guard checkIdentity(), available else { return false }
        guard frame.event == "agent.status" else { throw AskClientError.protocolMismatch }
        try AskV3Wire.validate(frame.data, kind: "statusEvent")
        let event = try JSONDecoder().decode(AskAgentStatusEvent.self, from: frame.data)
        guard frame.id == String(event.id) else { throw AskClientError.protocolMismatch }
        guard event.id > agentEventID, event.payload.agentId == agent?.id,
              state == nil || event.payload.revision >= state!.revision else { return false }
        let scope = generation
        if event.payload.epoch != state?.epoch {
            // Only bootstrap can establish a changed active pointer/generation.
            // An event alone must never activate another context.
            await activate()
        }
        guard valid(scope), event.payload.epoch == state?.epoch,
              acceptState(event.payload) else { return false }
        agentEventID = max(agentEventID, event.id)
        return true
    }

    func refreshState() async {
        guard checkIdentity(), available else { return }
        let scope = generation
        do {
            let incoming = try await api.state()
            guard valid(scope) else { return }
            if incoming.epoch != state?.epoch { await activate() }
            else { acceptState(incoming) }
        } catch {
            if valid(scope), !Task.isCancelled, !(error is CancellationError) { errorKey = key(error) }
        }
    }
    func suspend() { observationGeneration = UUID(); observing?.cancel(); observing = nil; chat?.suspendObservation(); chat?.closeFile() }
    func setSceneActive(_ active: Bool) {
        sceneActive = active
        if !active { suspend() }
        else if available && !visibleOwners.isEmpty && checkIdentity() { beginObservation() }
    }
    func canObserve(owner: UUID) -> Bool { sceneActive && visibleOwners.contains(owner) }
    func setVisible(_ visible: Bool, owner: UUID) {
        if visible { visibleOwners.insert(owner); if available && checkIdentity() { beginObservation() } }
        else { visibleOwners.remove(owner); if visibleOwners.isEmpty { suspend() } }
    }
    private func beginObservation() {
        guard observing == nil, sceneActive, !visibleOwners.isEmpty else { return }
        let scope = generation
        observing = Task { [weak self] in
            while let self, !Task.isCancelled, self.valid(scope) {
                do {
                    if let stream = self.stream {
                        for try await frame in stream.frames(for: try self.api.statusEventRequest(after: self.agentEventID)) {
                            guard !Task.isCancelled, self.valid(scope) else { return }
                            try await self.consumeStatusFrame(frame)
                        }
                    } else {
                        let page = try await self.api.statusEvents(after: self.agentEventID)
                        guard self.valid(scope) else { return }
                        if page.status.epoch != self.state?.epoch { await self.activate() }
                        else { self.acceptState(page.status) }
                        for event in page.events { self.acceptState(event.payload) }
                        self.agentEventID = max(self.agentEventID, page.nextEventId)
                    }
                    await self.refreshState()
                } catch {
                    if Task.isCancelled { return }
                    await self.refreshState()
                }
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    func loadArchives(reset: Bool = false) async {
        guard checkIdentity(), available else { return }
        let scope = generation
        do {
            let page = try await api.archives(after: reset ? nil : archiveCursor)
            guard valid(scope) else { return }
            if reset { archives = [] }
            for item in page.items {
                if let index = archives.firstIndex(where: { $0.id == item.id }) { archives[index] = item }
                else { archives.append(item) }
            }
            archiveCursor = page.nextCursor; hasMoreArchives = page.hasMore
        } catch { if valid(scope), !Task.isCancelled, !(error is CancellationError) { errorKey = key(error) } }
    }
    func archiveDetail(_ id: String) async throws -> AskContextArchiveDetail {
        guard checkIdentity(), available else { throw AskClientError.unavailable }
        let scope = generation; let result = try await api.archiveDetail(id: id)
        guard valid(scope) else { throw AskClientError.unauthorized }
        return result
    }
    /// A read/export never activates the chat or retries a decision outbox.
    func readCurrentRecord(stable: Bool = true) async throws -> AskPublicChatRecord {
        guard checkIdentity(), available, !restricted, let owner = agent, let currentState = state,
              let chat, !chat.inaccessible else { throw AskClientError.inaccessible }
        if stable {
            guard !busy, !operating, !loading else { throw AskChatReadError.busy }
            guard operation == nil, !chat.hasUnconfirmedMessages, chat.decisionOutbox.isEmpty, chat.decidingIDs.isEmpty else { throw AskChatReadError.pending }
        }
        let scope = generation
        let access = readAccessEpoch
        let expectedChat = chat
        let remote = try await api.agent()
        try validateRead(owner, epoch: currentState.epoch, scope: scope, access: access, expectedChat: expectedChat)
        guard sameReadOwner(remote, owner) else { throw AskChatReadError.changed }
        let before = try await api.state()
        try validateRead(owner, epoch: currentState.epoch, scope: scope, access: access, expectedChat: expectedChat)
        guard before.agentId == owner.id, before.epoch == currentState.epoch,
              before.conversationId == owner.activeConversationId else { throw AskChatReadError.changed }
        if stable && before.phase != "idle" { throw AskChatReadError.busy }
        acceptState(before)
        let result = try await AskChatReader.read(api: api, agentID: owner.id, userID: owner.userId, conversationID: owner.activeConversationId) {
            try self.validateRead(owner, epoch: before.epoch, scope: scope, access: access, expectedChat: expectedChat)
            if stable && (self.state?.revision != before.revision || self.busy || self.operating || self.chat?.hasUnconfirmedMessages != false) {
                throw AskChatReadError.changed
            }
        }
        let after = try await api.state()
        try validateRead(owner, epoch: before.epoch, scope: scope, access: access, expectedChat: expectedChat)
        guard after.agentId == owner.id, after.epoch == before.epoch,
              after.conversationId == owner.activeConversationId, after.phase != "restricted", after.lastError != "access_revoked",
              !stable || (after.phase == "idle" && after.revision == before.revision) else { throw AskChatReadError.changed }
        let finalOwner = try await api.agent()
        try validateRead(owner, epoch: before.epoch, scope: scope, access: access, expectedChat: expectedChat)
        guard sameReadOwner(finalOwner, owner) else { throw AskChatReadError.changed }
        if stable && (state?.revision != before.revision || busy || operating || operation != nil || self.chat?.hasUnconfirmedMessages != false || self.chat?.decisionOutbox.isEmpty != true) { throw AskChatReadError.changed }
        return result
    }

    func readArchiveRecord(_ id: String) async throws -> AskPublicChatRecord {
        guard checkIdentity(), available, let owner = agent, let epoch = state?.epoch else { throw AskClientError.inaccessible }
        let scope = generation
        let access = readAccessEpoch
        let expectedChat = chat
        let detail = try await api.archiveDetail(id: id)
        try validateRead(owner, epoch: epoch, scope: scope, access: access, expectedChat: expectedChat)
        guard detail.id == id else { throw AskClientError.protocolMismatch }
        let result = try AskPublicChatRecord.archive(detail)
        // A fresh permission check, not a cached list item's available flag.
        let verified = try await api.archiveDetail(id: id)
        try validateRead(owner, epoch: epoch, scope: scope, access: access, expectedChat: expectedChat)
        guard verified.id == id, verified.available, verified.status == "available", verified.readOnly, verified.version == 1, verified.messages == detail.messages else { throw AskChatReadError.changed }
        let remote = try await api.agent()
        try validateRead(owner, epoch: epoch, scope: scope, access: access, expectedChat: expectedChat)
        guard sameReadOwner(remote, owner) else { throw AskChatReadError.changed }
        return result
    }

    private func sameReadOwner(_ value: AskAgent, _ expected: AskAgent) -> Bool {
        value.id == expected.id && value.userId == expected.userId && value.activeConversationId == expected.activeConversationId
            && value.contextGeneration == expected.contextGeneration && value.contextStatus == expected.contextStatus
    }
    private func validateRead(_ expected: AskAgent, epoch: String, scope: UUID, access: UUID, expectedChat: AskConversationStore?) throws {
        try Task.checkCancellation()
        guard valid(scope), available, readAccessEpoch == access, let current = agent, sameReadOwner(current, expected), state?.epoch == epoch,
              chat === expectedChat, expectedChat?.inaccessible != true else { throw AskChatReadError.changed }
        if expected.contextStatus == "available" && (restricted || state?.phase == "restricted" || state?.lastError == "access_revoked") { throw AskClientError.inaccessible }
    }

    func updatePrompt(_ prompt: String, expectedVersion: Int) async throws {
        guard checkIdentity(), available else { throw AskClientError.unavailable }
        let scope = generation
        do {
            let updated = try await api.updatePrompt(prompt: prompt, expectedVersion: expectedVersion)
            guard valid(scope), updated.id == agent?.id else { throw AskClientError.unauthorized }
            mergePersonalPrompt(updated)
        } catch {
            if error as? AskClientError == .server("prompt_version_conflict"), valid(scope) {
                let current = try await api.agent()
                if valid(scope), current.id == agent?.id { mergePersonalPrompt(current) }
            }
            throw error
        }
    }

    private func mergePersonalPrompt(_ incoming: AskAgent) {
        guard let current = agent, incoming.id == current.id, incoming.userId == current.userId,
              incoming.promptVersion >= current.promptVersion else { return }
        agent = AskAgent(id: current.id, userId: current.userId, activeConversationId: current.activeConversationId,
                         userPrompt: incoming.userPrompt, promptVersion: incoming.promptVersion,
                         contextGeneration: current.contextGeneration, createdAt: current.createdAt,
                         updatedAt: incoming.updatedAt, contextStatus: current.contextStatus)
    }

    @discardableResult
    func perform(_ action: String, name: String = "", snapshotID: String? = nil, expectedConversationID: String? = nil) async -> Bool {
        guard let agent, checkIdentity() else { return false }
        guard canManage else { errorKey = busy ? "agent.contextBusy" : "agent.operationUnknown"; return false }
        if let expectedConversationID, expectedConversationID != agent.activeConversationId {
            await activate(); errorKey = "agent.contextChanged"; return false
        }
        guard ["save", "archive", "clear", "restore"].contains(action), name.utf16.count <= 240,
              name.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) && !CharacterSet.illegalCharacters.contains($0) }) else {
            errorKey = "ask.private.invalidInput"; return false
        }
        if restricted && action != "clear" { errorKey = "agent.restricted"; return false }
        let item: PendingContextOperation
        if let operation {
            guard operation.action == action, operation.snapshotID == snapshotID, operation.name == name else {
                errorKey = "agent.operationUnknown"; return false
            }
            item = operation
            await activate()
            guard canManage else { return false }
        } else {
            item = PendingContextOperation(id: UUID().uuidString, action: action, conversationID: agent.activeConversationId, name: name, snapshotID: snapshotID)
            operation = item
            do { try persistOperation() } catch { errorKey = "ask.private.outboxUnavailable"; return false }
        }
        operating = true
        let lockedChat = chat; lockedChat?.contextWriteLocked = true
        let scope = generation
        defer {
            lockedChat?.contextWriteLocked = false
            if valid(scope) { operating = false }
        }
        do {
            switch item.action {
            case "save":
                let receipt = try await api.save(name: item.name, requestID: item.id, expectedConversationID: item.conversationID)
                guard valid(scope) else { return false }; accept(receipt.agent, state: receipt.state)
            case "archive":
                let receipt = try await api.archive(name: item.name, requestID: item.id, expectedConversationID: item.conversationID)
                guard valid(scope) else { return false }; accept(receipt.agent, state: receipt.state)
            case "clear":
                let receipt = try await api.clear(requestID: item.id, expectedConversationID: item.conversationID)
                guard valid(scope) else { return false }; accept(receipt.agent, state: receipt.state)
            case "restore":
                guard let id = item.snapshotID else { throw AskClientError.invalidInput }
                let receipt = try await api.restore(snapshotID: id, requestID: item.id, expectedConversationID: item.conversationID)
                guard valid(scope) else { return false }; accept(receipt.agent, state: receipt.state)
            default: throw AskClientError.invalidInput
            }
            operation = nil; try persistOperation()
            errorKey = nil
            await activate() // Current pointer wins, never a historical receipt.conversation.
            return valid(scope)
        } catch {
            guard valid(scope) else { return false }
            let failureKey = error is CancellationError ? "agent.operationUnknown" : key(error)
            errorKey = failureKey
            if let failure = error as? AskClientError, case .server(let code) = failure,
               ["context_busy", "context_changed", "invalid_snapshot_input", "invalid_snapshot_name", "invalid_snapshot_action", "snapshot_integrity_failed", "source_access_revoked", "method_not_allowed", "not_implemented"].contains(code) {
                operation = nil; try? persistOperation()
                if code == "context_changed" {
                    // The server definitively rejected the old pointer. Refresh the
                    // current owner/context before another explicit user decision;
                    // never silently issue a new mutation or change the original key.
                    await activate()
                    guard valid(scope) else { return false }
                    errorKey = failureKey
                }
            }
        }
        return false
    }
    private func persistOperation() throws {
        guard let identity else { throw AskClientError.unauthorized }
        try FileManager.default.createDirectory(at: operationDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var url = operationDirectory; var values = URLResourceValues(); values.isExcludedFromBackup = true; try? url.setResourceValues(values)
        let data = try JSONEncoder().encode(operation)
        try data.write(to: operationDirectory.appendingPathComponent(identity + ".json"), options: [.atomic, .completeFileProtection])
    }
    func validateIdentity() { _ = checkIdentity() }
    private func checkIdentity() -> Bool {
        guard let current = api.identity, current == identity else {
            generation = UUID(); suspend(); chat?.validateIdentity(); chat = nil
            agent = nil; state = nil; archives = []; operation = nil; available = false
            return false
        }
        return true
    }
    private func valid(_ scope: UUID) -> Bool { scope == generation && checkIdentity() }
    private func key(_ error: Error) -> String {
        switch error as? AskClientError {
        case .server("method_not_allowed"), .server("not_implemented"): return "service.unsupported"
        case .server("source_access_revoked"): return "agent.restricted"
        case .server("context_busy"): return "agent.contextBusy"
        case .server("context_changed"): return "agent.contextChanged"
        case .server("prompt_version_conflict"): return "agent.promptConflict"
        case .protocolMismatch, .unavailable, .inaccessible: return "agent.unavailable"
        default: return (error as? AskClientError)?.messageKey ?? "error.offline"
        }
    }
}
private struct PendingContextOperation: Codable {
    let id: String
    let action: String
    let conversationID: String
    let name: String
    let snapshotID: String?
}

/// Reuses the audited conversation reducer while keeping v3 routing separate.
private final class AskAgentConversationBridge: AskServing {
    let agentAPI: AskAgentServing
    let legacy: AskServing
    let conversationID: String
    init(agentAPI: AskAgentServing, legacy: AskServing, conversationID: String) {
        self.agentAPI = agentAPI; self.legacy = legacy; self.conversationID = conversationID
    }
    var identity: String? { agentAPI.identity }
    func snapshot(briefID: String, conversationID: String?, cursors: AskCursors) async throws -> AskSnapshot {
        try await agentAPI.context(conversationID: self.conversationID, cursors: cursors)
    }
    func enqueue(briefID: String, text: String, requestID: String, attachmentIds: [String]) async throws -> AskAcceptedMessage {
        try await enqueueSourced(briefID: briefID, text: text, requestID: requestID, attachmentIds: attachmentIds, sourceBriefID: nil)
    }
    func enqueueSourced(briefID: String, text: String, requestID: String, attachmentIds: [String], sourceBriefID: String?) async throws -> AskAcceptedMessage {
        guard attachmentIds.isEmpty else { throw AskClientError.unavailable }
        let receipt = try await agentAPI.enqueue(text: text, requestID: requestID, sourceBriefID: sourceBriefID)
        return AskAcceptedMessage(conversation: receipt.conversation, message: receipt.message, execution: receipt.execution, reused: receipt.reused)
    }
    func uploadAttachment(fileURL: URL, mimeType: String) async throws -> String { throw AskClientError.unavailable }
    func cancel(conversationID: String, executionID: String) async throws -> AskExecution { try await legacy.cancel(conversationID: conversationID, executionID: executionID) }
    func decide(conversationID: String, proposalID: String, decision: String, requestID: String, expectedVersion: Int) async throws -> AskDecisionReceipt {
        try await legacy.decide(conversationID: conversationID, proposalID: proposalID, decision: decision, requestID: requestID, expectedVersion: expectedVersion)
    }
    func receipt(conversationID: String, proposalID: String) async throws -> AskMinimalReceipt { try await legacy.receipt(conversationID: conversationID, proposalID: proposalID) }
    func download(conversationID: String, artifact: AskArtifact) async throws -> Data { try await legacy.download(conversationID: conversationID, artifact: artifact) }
    func eventRequest(conversationID: String, after: Int) throws -> URLRequest { try legacy.eventRequest(conversationID: conversationID, after: after) }
}
