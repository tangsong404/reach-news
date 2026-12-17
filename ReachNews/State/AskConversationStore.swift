import Foundation
import Observation

@MainActor
@Observable
final class AskConversationStore {
    let briefID: String
    let isAgentContext: Bool
    let boundConversationID: String?
    var sourceBriefID: String? = nil
    var contextWriteLocked = false
    private(set) var conversation: AskConversation?
    private(set) var supportsApprovalV2 = false
    private(set) var decisionOutbox: [AskPendingDecision] = []
    private(set) var safeReceipts: [AskMinimalReceipt] = []
    private(set) var transientRunningProposals: Set<String> = []
    private(set) var messages: [AskMessage] = []
    private(set) var executions: [AskExecution] = []
    private(set) var activities: [AskActivity] = []
    private(set) var proposals: [AskProposal] = []
    private(set) var artifacts: [AskArtifact] = []
    private(set) var pending: [AskPendingMessage] = []
    private(set) var sendingIDs: Set<String> = []
    private(set) var decidingIDs: Set<String> = []
    private(set) var cancellingIDs: Set<String> = []
    private(set) var isLoading = false
    /// The server's attachment capability, from the latest snapshot. Nil
    /// means unsupported: the plus button stays hidden.
    private(set) var attachmentCapability: AskAttachmentCapability? = nil
    var attachmentsEnabled: Bool { attachmentCapability?.images == true }
    /// Images processed for the current draft, waiting to be sent with it.
    var draftAttachments: [AskPendingAttachment] = []
    private var draftAttachmentRequestID: String? = nil
    private let attachmentProcessor = AskAttachmentProcessor()
    /// True once the first snapshot refresh has succeeded. The empty state
    /// shows a loading skeleton until this flips, so the page never flashes
    /// an empty state while the first load is still in flight.
    private(set) var hasCompletedInitialRefresh = false
    private(set) var isConnected = false
    private(set) var inaccessible = false
    private(set) var errorKey: String?
    private(set) var lastEventID = 0
    private(set) var noticeKey: String?
    private(set) var fileText: String?
    private(set) var fileArtifact: AskArtifact?
    private(set) var isDownloading = false
    var draft = ""

    @ObservationIgnored private let api: AskServing
    @ObservationIgnored private let stream: AskEventStreaming?
    @ObservationIgnored private var identity: String?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var observingTask: Task<Void, Never>?
    @ObservationIgnored private var synchronizing = false
    @ObservationIgnored private var syncAgain = false
    @ObservationIgnored private var observationEpoch = UUID()
    @ObservationIgnored private let journal: AskPendingJournal
    @ObservationIgnored private var initialQuestionID: String?
    @ObservationIgnored private var initialQuestionText: String?
    @ObservationIgnored private var initialQuestionSource: String?
    @ObservationIgnored private var initialQuestionContext: String?
    @ObservationIgnored private let onUnauthorized: () -> Void
    @ObservationIgnored private var exportedURL: URL?
    @ObservationIgnored private var fileEpoch = UUID()
    @ObservationIgnored private var downloadTask: Task<Data, Error>?
    @ObservationIgnored private var receiptHandles: [AskPendingDecision] = []
    @ObservationIgnored private var refreshSerial = 0

    init(briefID: String, api: AskServing, stream: AskEventStreaming? = AskURLSessionEventStream(),
         journal: AskPendingJournal = AskPendingJournal(), isAgentContext: Bool = false, boundConversationID: String? = nil, onUnauthorized: @escaping () -> Void = {}) {
        self.briefID = briefID
        self.isAgentContext = isAgentContext
        self.boundConversationID = boundConversationID
        self.api = api
        self.stream = stream
        self.onUnauthorized = onUnauthorized
        self.identity = api.identity
        self.journal = journal
        if let identity = api.identity {
            let entry = journal.load(identity: identity, briefID: briefID)
            self.pending = entry.pending
            self.decisionOutbox = entry.decisions ?? []
            self.receiptHandles = entry.receiptHandles ?? entry.decisions ?? []
            self.initialQuestionID = entry.initialID
            self.initialQuestionText = entry.initialText
            self.initialQuestionSource = entry.initialSourceBriefId
            self.initialQuestionContext = entry.initialConversationId
        }
    }
    deinit { observingTask?.cancel() }

    var canSend: Bool {
        conversation?.kind != "brief" && !contextWriteLocked && !inaccessible && conversation != nil && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && draft.utf16.count <= 20_000
            && !pending.contains { $0.text == draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
    var hasUnconfirmedMessages: Bool {
        if !pending.isEmpty || !sendingIDs.isEmpty { return true }
        if let id = initialQuestionID, let text = initialQuestionText {
            return !executions.contains { execution in
                execution.requestId == id && messages.contains { $0.id == execution.messageId && $0.text == text }
            }
        }
        return false
    }
    var running: AskExecution? { executions.first { $0.status == "running" } }
    var pendingProposals: [AskProposal] { proposals.filter { canDecide($0) } }
    func canDecide(_ proposal: AskProposal, at date: Date = Date()) -> Bool {
        guard let current = proposals.first(where: { $0.id == proposal.id }),
              current == proposal else { return false }
        let operations: Set<String> = ["channel.create", "channel.edit", "channel.delete", "channel.subscribe", "channel.unsubscribe", "follow.create", "follow.cancel"]
        guard conversation?.kind != "brief", supportsApprovalV2, proposal.isV2, proposal.summary?.isEmpty == false,
              proposal.actionable(at: date), !inaccessible, operations.contains(proposal.operation),
              let execution = executions.first(where: { $0.id == proposal.executionId }) else { return false }
        return proposal.actionStatus == "not_started" && proposal.decision == nil
            && execution.status == "waiting_approval" && execution.waitingRequestId == proposal.id
            && execution.cancelRequestedAt == nil
    }
    var activeExecutions: [AskExecution] { executions.filter(\.active) }
    var hasWork: Bool { !activeExecutions.isEmpty }

    func activate(initialQuestion: String? = nil, requestID: String? = nil, sourceBriefID: String? = nil) async {
        guard checkIdentity() else { return }
        if inaccessible { await refreshSafeReceipts(); return }
        if let initialQuestion, !initialQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if initialQuestionText != initialQuestion || (requestID != nil && initialQuestionID != requestID) {
                initialQuestionText = initialQuestion
                initialQuestionID = requestID ?? UUID().uuidString
                initialQuestionSource = sourceBriefID
                initialQuestionContext = conversation?.id ?? boundConversationID
                persistPending()
            }
        }
        await refresh()
        guard conversation != nil, !inaccessible, checkIdentity(), !Task.isCancelled else { return }
        if let text = initialQuestionText, let id = initialQuestionID,
           !executions.contains(where: { $0.requestId == id }), !pending.contains(where: { $0.id == id }) {
            if isAgentContext && initialQuestionContext != conversation?.id {
                errorKey = "agent.contextChanged"
            } else {
                await submit(AskPendingMessage(id: id, text: text, sourceBriefId: isAgentContext ? initialQuestionSource : sourceBriefID, expectedConversationId: conversation?.id), clearDraft: false)
            }
        }
        for item in decisionOutbox {
            guard !Task.isCancelled else { return }
            await retryDecision(item)
        }
        guard !Task.isCancelled else { return }
        beginObservation()
    }

    /// Read all independent pages from zero: rowid cursors alone cannot refresh existing entity states.
    func refresh() async {
        guard !inaccessible, checkIdentity() else { return }
        if synchronizing {
            syncAgain = true
            let scope = generation
            while synchronizing && scope == generation && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            if scope == generation && !Task.isCancelled && !inaccessible { await refresh() }
            return
        }
        synchronizing = true
        syncAgain = false
        isLoading = conversation == nil
        let scope = generation
        defer {
            if scope == generation {
                synchronizing = false; isLoading = false
                syncAgain = false
            }
        }
        do {
            let startRevision = revision
            var cursors = AskCursors()
            var pages: [AskSnapshot] = []
            for _ in 0..<10_000 {
                let page = try await api.snapshot(briefID: briefID, conversationID: conversation?.id, cursors: cursors)
                guard valid(scope), (isAgentContext ? page.conversation.kind == "agent" : page.conversation.briefId == briefID),
                      conversation == nil || page.conversation == conversation || page.conversation.id == conversation?.id else {
                    if valid(scope) { revoke() }; return
                }
                if let first = pages.first {
                    guard first.conversation.id == page.conversation.id,
                          first.conversation.userId == page.conversation.userId else { throw AskClientError.protocolMismatch }
                }
                try validateScope(page)
                pages.append(page)
                if !page.hasMore.any { break }
                let next = page.cursors
                guard next != cursors else { throw AskClientError.protocolMismatch }
                cursors = next
            }
            guard let first = pages.first, let last = pages.last, !last.hasMore.any else { throw AskClientError.protocolMismatch }
            guard valid(scope) else { return }
            // A write/event arrived during the read. Discard this snapshot rather than restore old states.
            guard revision == startRevision else { syncAgain = true; return }
            // The first page is the entity watermark. Replay every event read on later pages
            // over the assembled records before advancing the event cursor.
            let baseline = first.events.map(\.id).max() ?? 0
            if let version = first.protocolVersion, version != 1 && version != 2 && !(isAgentContext && version == 3) { throw AskClientError.protocolMismatch }
            supportsApprovalV2 = first.supportsApprovalV2
            attachmentCapability = first.capabilities?.attachments
            conversation = first.conversation
            messages = unique(pages.flatMap(\.messages)).sorted { $0.seq < $1.seq }
            let previousExecutions = executions
            executions = unique(pages.flatMap(\.executions)).sorted { $0.createdAt < $1.createdAt }
            for previous in previousExecutions {
                if let incoming = executions.first(where: { $0.id == previous.id }),
                   previous.updatedAt > incoming.updatedAt || (["completed", "failed", "cancelled"].contains(previous.status) && incoming.active) {
                    merge(previous, into: &executions)
                }
            }
            activities = unique(pages.flatMap(\.activities))
            let previousProposals = proposals
            proposals = unique(pages.flatMap(\.proposals))
            for previous in previousProposals {
                if let index = proposals.firstIndex(where: { $0.id == previous.id }),
                   (previous.version ?? 0) > (proposals[index].version ?? 0) { proposals[index] = previous }
            }
            transientRunningProposals = transientRunningProposals.filter { id in
                guard let proposal = proposals.first(where: { $0.id == id }) else { return false }
                return ["queued", "running"].contains(proposal.actionStatus ?? "")
            }
            artifacts = unique(pages.flatMap(\.artifacts))
            for event in pages.flatMap(\.events).filter({ $0.id > baseline }).sorted(by: { $0.id < $1.id }) {
                patch(event)
            }
            lastEventID = max(lastEventID, baseline)
            reconcilePending()
            refreshSerial += 1
            errorKey = nil
            hasCompletedInitialRefresh = true
        } catch { handle(error, scope: scope) }
    }

    func send() async { await send(sourceBriefID: sourceBriefID) }

    func send(sourceBriefID: String?, quoting quote: AskMessageQuote? = nil) async {
        guard conversation?.kind != "brief", !contextWriteLocked, !inaccessible, conversation != nil, checkIdentity() else { return }
        let original = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty else { return }
        if let quote, quote.conversationID != conversation?.id { errorKey = "ask.quote.expired"; return }
        let text = quote?.body(reply: original) ?? original
        guard text.utf16.count <= 20_000 else { errorKey = "ask.message.tooLong"; return }
        if let existing = pending.first(where: { $0.text == text && $0.sourceBriefId == sourceBriefID && $0.expectedConversationId == conversation?.id }) {
            if quote != nil { await retry(existing) }
            return
        }
        let requestID = draftAttachmentRequestID ?? UUID().uuidString
        let item = AskPendingMessage(id: requestID, text: text, sourceBriefId: sourceBriefID,
                                     expectedConversationId: conversation?.id, composerDraft: quote == nil ? nil : original, attachments: draftAttachments)
        draftAttachments = []
        draftAttachmentRequestID = nil
        await submit(item, clearDraft: true)
    }

    /// How many more images the user may add to this draft. The limit comes
    /// from the server capability when present, else the client fallback.
    var remainingAttachmentSlots: Int {
        let limit = attachmentCapability?.maxCount ?? AskAttachmentProcessor.maxCount
        return max(0, limit - draftAttachments.count)
    }

    /// Processes one picked image into the draft. Returns an error key when
    /// the image cannot be used, or nil on success.
    func addDraftAttachment(data: Data) async -> String? {
        guard attachmentsEnabled else { return "ask.attachment.unsupportedType" }
        guard remainingAttachmentSlots > 0 else { return "ask.attachment.limitReached" }
        let requestID = draftAttachmentRequestID ?? UUID().uuidString
        do {
            let attachment = try await attachmentProcessor.process(
                data, requestID: requestID,
                maxBytes: attachmentCapability?.maxBytes ?? AskAttachmentProcessor.maxBytes)
            draftAttachmentRequestID = requestID
            draftAttachments.append(attachment)
            return nil
        } catch let failure as AskAttachmentProcessor.Failure {
            switch failure {
            case .tooLarge: return "ask.attachment.tooLarge"
            case .unsupportedType: return "ask.attachment.unsupportedType"
            case .decodeFailed: return "ask.attachment.decodeFailed"
            }
        } catch {
            return "ask.attachment.decodeFailed"
        }
    }

    func removeDraftAttachment(_ attachment: AskPendingAttachment) {
        draftAttachments.removeAll { $0.id == attachment.id }
        try? FileManager.default.removeItem(at: attachment.fileURL)
        if draftAttachments.isEmpty { draftAttachmentRequestID = nil }
    }

    func discardLocalPending(_ item: AskPendingMessage) {
        guard checkIdentity(), !sendingIDs.contains(item.id) else { return }
        pending.removeAll { $0.id == item.id }
        persistPending()
        AskAttachmentProcessor.removeTempFiles(requestID: item.id)
    }

    func retry(_ item: AskPendingMessage) async {
        guard !sendingIDs.contains(item.id), checkIdentity(), !inaccessible else { return }
        // Unknown transmission outcomes must be reconciled first, not posted under a new key.
        await refresh()
        guard !inaccessible, checkIdentity() else { return }
        if executions.contains(where: { $0.requestId == item.id }) { reconcilePending(); return }
        guard pending.contains(where: { $0.id == item.id }) else { return }
        if isAgentContext, item.expectedConversationId != conversation?.id {
            errorKey = "agent.contextChanged"; return
        }
        await submit(item, clearDraft: draft.trimmingCharacters(in: .whitespacesAndNewlines) == (item.composerDraft ?? item.text))
    }

    private func submit(_ item: AskPendingMessage, clearDraft: Bool) async {
        if conversation?.kind == "brief" { errorKey = "agent.legacyReadOnly"; return }
        guard !contextWriteLocked, !sendingIDs.contains(item.id), !inaccessible, conversation != nil, checkIdentity() else { return }
        if isAgentContext, item.expectedConversationId != conversation?.id { errorKey = "agent.contextChanged"; return }
        if !pending.contains(where: { $0.id == item.id }) { pending.append(item) }
        guard persistPending() else { return }
        sendingIDs.insert(item.id)
        let scope = generation
        defer { if scope == generation { sendingIDs.remove(item.id) } }
        do {
            var working = item
            var attachmentIDs: [String] = []
            for attachment in working.attachments {
                if attachment.status == .uploaded, let serverID = attachment.serverID {
                    attachmentIDs.append(serverID)
                    continue
                }
                if attachment.status == .failed
                    || !FileManager.default.fileExists(atPath: attachment.fileURL.path) {
                    // The file is gone from Caches (the system may purge it):
                    // the image is permanently unusable, so it is dropped and
                    // the text goes through with the surviving attachments.
                    // A network failure is different — it aborts the send so
                    // a retry can re-attempt the upload.
                    working = working.updatingAttachment(attachment.id, status: .failed)
                    if let index = pending.firstIndex(where: { $0.id == working.id }) {
                        pending[index] = working; persistPending()
                    }
                    continue
                }
                working = working.updatingAttachment(attachment.id, status: .uploading)
                if let index = pending.firstIndex(where: { $0.id == working.id }) {
                    pending[index] = working; persistPending()
                }
                let serverID = try await api.uploadAttachment(fileURL: attachment.fileURL, mimeType: attachment.mimeType)
                guard valid(scope), !inaccessible else { return }
                working = working.updatingAttachment(attachment.id, status: .uploaded, serverID: serverID)
                attachmentIDs.append(serverID)
                if let index = pending.firstIndex(where: { $0.id == working.id }) {
                    pending[index] = working; persistPending()
                }
            }
            guard valid(scope), !inaccessible else { return }
            let accepted = try await api.enqueueSourced(briefID: briefID, text: item.text, requestID: item.id, attachmentIds: attachmentIDs, sourceBriefID: item.sourceBriefId)
            guard valid(scope) else { return }
            if isAgentContext && accepted.conversation.id != conversation?.id {
                // A replay may refer to a pre-CLEAR execution. Acknowledge it without
                // switching the active UI or copying its old private messages.
                guard accepted.execution.requestId == item.id, accepted.message.text == item.text,
                      accepted.conversation.userId == conversation?.userId,
                      accepted.message.conversationId == accepted.conversation.id,
                      accepted.execution.conversationId == accepted.conversation.id,
                      accepted.execution.messageId == accepted.message.id else { throw AskClientError.protocolMismatch }
                pending.removeAll { $0.id == item.id }
                if initialQuestionID == item.id { initialQuestionText = nil; initialQuestionID = nil; initialQuestionSource = nil; initialQuestionContext = nil }
                persistPending()
                await refresh()
                return
            }
            guard accepted.conversation.id == conversation?.id,
                  accepted.conversation.userId == conversation?.userId,
                  (isAgentContext ? accepted.conversation.kind == "agent" : accepted.conversation.briefId == briefID),
                  accepted.message.conversationId == conversation?.id,
                  accepted.execution.conversationId == conversation?.id,
                  accepted.execution.requestId == item.id,
                  accepted.message.id == accepted.execution.messageId,
                  accepted.message.text == item.text else { throw AskClientError.protocolMismatch }
            revision += 1
            merge(accepted.message, into: &messages)
            messages.sort { $0.seq < $1.seq }
            merge(accepted.execution, into: &executions)
            pending.removeAll { $0.id == item.id }
            if isAgentContext { initialQuestionText = nil; initialQuestionID = nil; initialQuestionSource = nil; initialQuestionContext = nil }
            persistPending()
            AskAttachmentProcessor.removeTempFiles(requestID: item.id)
            if clearDraft && draft.trimmingCharacters(in: .whitespacesAndNewlines) == (item.composerDraft ?? item.text) { draft = "" }
            errorKey = nil
        } catch {
            guard valid(scope) else { return }
            if let index = pending.firstIndex(where: { $0.id == item.id }) { pending[index].unknown = true }
            persistPending()
            handle(error, scope: scope)
            let failureKey = errorKey
            if !inaccessible { await refresh() }
            if valid(scope), !inaccessible, pending.contains(where: { $0.id == item.id }) {
                errorKey = failureKey
            }
        }
    }

    func cancel(_ execution: AskExecution) async {
        guard let conversation, execution.conversationId == conversation.id, execution.active,
              !cancellingIDs.contains(execution.id), !inaccessible, checkIdentity() else { return }
        cancellingIDs.insert(execution.id)
        let scope = generation
        defer { if scope == generation { cancellingIDs.remove(execution.id) } }
        do {
            let updated = try await api.cancel(conversationID: conversation.id, executionID: execution.id)
            guard valid(scope), updated.id == execution.id, updated.conversationId == conversation.id else { return }
            revision += 1
            merge(updated, into: &executions)
            await refresh()
        } catch {
            handle(error, scope: scope)
            if valid(scope), !inaccessible { await refresh() }
        }
    }

    func decide(_ proposal: AskProposal, decision: String, sourceChannelID: String) async {
        guard let conversation, proposal.conversationId == conversation.id, canDecide(proposal),
              ["approve", "reject"].contains(decision), !decidingIDs.contains(proposal.id),
              !inaccessible, checkIdentity(), let version = proposal.version else { return }
        if let original = decisionOutbox.first(where: { $0.proposalId == proposal.id }) {
            await retryDecision(original)
            return
        }
        let item = AskPendingDecision(conversationId: conversation.id, proposalId: proposal.id,
                                      executionId: proposal.executionId, decision: decision,
                                      requestId: UUID().uuidString, expectedVersion: version)
        decisionOutbox.append(item)
        receiptHandles.append(item)
        guard persistPending() else { return }
        await transmitDecision(item)
    }

    func retryDecision(_ item: AskPendingDecision) async {
        guard checkIdentity(), !decidingIDs.contains(item.proposalId) else { return }
        if conversation?.kind == "brief" { await reconcileReceipt(item); return }
        if inaccessible { await reconcileReceipt(item); return }
        let serial = refreshSerial
        await refresh()
        guard refreshSerial > serial, !inaccessible, checkIdentity() else { return }
        if let current = proposals.first(where: { $0.id == item.proposalId }), current.status != "pending" {
            decisionOutbox.removeAll { $0.id == item.id }; persistPending(); return
        }
        // The exact original UUID/version/choice is reused; never authorize newly changed parameters.
        await transmitDecision(item)
    }

    private func transmitDecision(_ item: AskPendingDecision) async {
        guard conversation?.kind != "brief", !inaccessible, supportsApprovalV2, checkIdentity(), !decidingIDs.contains(item.proposalId) else { return }
        decidingIDs.insert(item.proposalId)
        let scope = generation
        let actor = identity
        defer { if scope == generation { decidingIDs.remove(item.proposalId) } }
        do {
            let receipt = try await api.decide(conversationID: item.conversationId, proposalID: item.proposalId,
                                               decision: item.decision, requestID: item.requestId, expectedVersion: item.expectedVersion)
            guard api.identity == actor else { return }
            if scope != generation { await reconcileReceipt(item); return }
            guard receipt.proposal.id == item.proposalId, receipt.proposal.conversationId == item.conversationId,
                  receipt.proposal.executionId == item.executionId else { throw AskClientError.protocolMismatch }
            if let execution = receipt.execution {
                guard execution.id == item.executionId, execution.conversationId == item.conversationId else { throw AskClientError.protocolMismatch }
            }
            if let message = receipt.decisionMessage {
                guard message.conversationId == item.conversationId, message.executionId == item.executionId,
                      message.proposalId == item.proposalId, message.kind == "approval_decision" else { throw AskClientError.protocolMismatch }
                merge(message, into: &messages); messages.sort { $0.seq < $1.seq }
            }
            revision += 1
            mergeProposal(receipt.proposal)
            if let execution = receipt.execution { mergeExecution(execution) }
            errorKey = receipt.code.map { decisionErrorKey($0) }
            await refresh() // Current snapshot, not the frozen receipt, is the latest state.
            if scope != generation {
                await reconcileReceipt(item)
                return
            }
            if let code = receipt.code { errorKey = decisionErrorKey(code) }
            if receipt.decisionMessage != nil || receipt.proposal.status != "pending" {
                decisionOutbox.removeAll { $0.id == item.id }; persistPending()
            }
        } catch {
            guard api.identity == actor else { return }
            if scope != generation || error as? AskClientError == .inaccessible {
                if !inaccessible { revoke() }
                await reconcileReceipt(item)
            } else {
                handle(error, scope: scope)
                let reason = errorKey
                if error as? AskClientError == .server("proposal_version_conflict") {
                    // This request was definitively rejected. A later explicit user choice
                    // may bind a fresh key to the newly reviewed version, never auto-approve.
                    decisionOutbox.removeAll { $0.id == item.id }
                    receiptHandles.removeAll { $0.id == item.id }
                    persistPending()
                }
                await refresh()
                if !inaccessible { errorKey = reason }
            }
        }
    }

    func refreshSafeReceipts() async {
        guard checkIdentity() else { return }
        for item in receiptHandles { await reconcileReceipt(item) }
    }

    func reconcileReceipt(_ item: AskPendingDecision) async {
        guard checkIdentity() else { return }
        let actor = identity
        do {
            let receipt = try await api.receipt(conversationID: item.conversationId, proposalID: item.proposalId)
            guard api.identity == actor, receipt.id == item.proposalId,
                  receipt.conversationId == item.conversationId, receipt.executionId == item.executionId else { return }
            mergeSafeReceipt(receipt, conversationID: item.conversationId, executionID: item.executionId)
            if let effective = safeReceipts.first(where: { $0.id == receipt.id }) {
                if ["succeeded", "failed", "skipped"].contains(effective.actionStatus) {
                    noticeKey = effective.succeeded ? (effective.result?.accessLost == true ? "ask.private.approvedAccessEnded" : "ask.private.businessCompleted")
                        : effective.actionStatus == "skipped" ? "ask.v2.skipped" : "ask.private.status.failed"
                } else { noticeKey = "ask.v2.resultUnknown" }
            }
            // No full private entity or model read is restored by this result.
        } catch {
            if api.identity == actor,
               !safeReceipts.contains(where: { $0.id == item.proposalId && ["succeeded", "failed", "skipped"].contains($0.actionStatus) }) {
                noticeKey = "ask.v2.resultUnknown"
            }
        }
    }

    private func decisionErrorKey(_ code: String) -> String {
        switch code {
        case "proposal_version_conflict": return "ask.v2.versionConflict"
        case "request_id_conflict": return "ask.private.requestConflict"
        case "proposal_expired": return "ask.private.status.expired"
        case "execution_stopped": return "ask.private.status.cancelled"
        default: return "ask.private.proposalInvalid"
        }
    }

    func preview(_ artifact: AskArtifact) async {
        guard let conversation, artifact.conversationId == conversation.id, !isDownloading,
              !inaccessible, checkIdentity() else { return }
        closeFile()
        isDownloading = true
        let epoch = fileEpoch
        let scope = generation
        defer { if scope == generation && fileEpoch == epoch { isDownloading = false; downloadTask = nil } }
        let task = Task { try await api.download(conversationID: conversation.id, artifact: artifact) }
        downloadTask = task
        do {
            let data = try await task.value
            guard valid(scope), fileEpoch == epoch, !inaccessible, let text = String(data: data, encoding: .utf8) else { return }
            fileText = text
            fileArtifact = artifact
        } catch AskClientError.inaccessible {
            // Missing artifact is not by itself proof that the conversation is revoked.
            await refresh()
            if valid(scope), fileEpoch == epoch, !inaccessible { errorKey = "ask.private.fileUnavailable" }
        } catch {
            if fileEpoch == epoch { handle(error, scope: scope) }
        }
    }

    func fileForExport() throws -> URL? {
        guard let text = fileText, let artifact = fileArtifact, !inaccessible, checkIdentity() else { return nil }
        if let exportedURL, FileManager.default.fileExists(atPath: exportedURL.path) { return exportedURL }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let name = String(artifact.name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }.prefix(100))
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ask-export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name.isEmpty || name == "." || name == ".." ? "result.txt" : name)
        try Data(text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        exportedURL = url
        return url
    }
    func closeFile() {
        fileEpoch = UUID()
        downloadTask?.cancel(); downloadTask = nil; isDownloading = false
        fileText = nil; fileArtifact = nil
        if let url = exportedURL {
            // Only the exact temporary export created above is removed, never a user's saved copy.
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
        exportedURL = nil
    }

    func suspendObservation() {
        observationEpoch = UUID()
        observingTask?.cancel(); observingTask = nil; isConnected = false
    }
    func validateIdentity() { _ = checkIdentity() }
    func invalidateActiveContext() { revoke() }
    func retireForContextChange() {
        // Preserve the identity-bound outbox for explicit reconciliation, but
        // invalidate every in-flight response/write chain on the old context.
        generation = UUID(); revision += 1; suspendObservation(); closeFile()
        inaccessible = true; conversation = nil; messages = []; executions = []
        proposals = []; activities = []; artifacts = []; draft = ""
        sourceBriefID = nil
    }

    func resumeReadOnlyObservation() {
        guard checkIdentity(), !inaccessible, conversation != nil, !Task.isCancelled else { return }
        beginObservation()
    }

    private func beginObservation() {
        guard observingTask == nil, conversation != nil, !inaccessible else { return }
        let scope = generation
        observationEpoch = UUID()
        let epoch = observationEpoch
        observingTask = Task { [weak self] in
            var failures = 0
            while let self, !Task.isCancelled, self.observationEpoch == epoch, self.valid(scope), !self.inaccessible {
                guard let conversation = self.conversation else { break }
                if let stream = self.stream {
                    do {
                        let request = try self.api.eventRequest(conversationID: conversation.id, after: self.lastEventID)
                        for try await frame in stream.frames(for: request) {
                            guard !Task.isCancelled, self.observationEpoch == epoch, self.valid(scope), !self.inaccessible else { break }
                            self.isConnected = true
                            try await self.consumeConversationFrame(frame)
                            if self.inaccessible { return }
                        }
                        failures = 0
                    } catch {
                        if Task.isCancelled { break }
                        failures += 1
                        if error as? AskClientError == .unauthorized || error as? AskClientError == .inaccessible {
                            self.handle(error, scope: scope); break
                        }
                    }
                }
                guard !Task.isCancelled, self.observationEpoch == epoch, self.valid(scope), !self.inaccessible else { break }
                self.isConnected = false
                self.transientRunningProposals = []
                await self.refresh() // Also the supported new-protocol JSON fallback.
                try? await Task.sleep(nanoseconds: UInt64(min(15, max(2, failures * 2))) * 1_000_000_000)
            }
        }
    }

    /// Both live v3 streams use the same strict public DTO gate as HTTP.
    /// A malformed event never reaches the reducer or advances its cursor.
    func consumeConversationFrame(_ frame: AskStreamFrame) async throws {
        guard checkIdentity(), !inaccessible, conversation != nil else { return }
        if frame.event == "access.revoked" {
            if isAgentContext { try AskV3Wire.validate(frame.data, kind: "AccessRevoked") }
            revoke(); return
        }
        if isAgentContext { try AskV3Wire.validate(frame.data, kind: "Event") }
        let event = try JSONDecoder().decode(AskEvent.self, from: frame.data)
        await apply(event, scope: generation)
    }

    private func apply(_ event: AskEvent, scope: UUID) async {
        guard valid(scope), event.conversationId == conversation?.id, event.id > lastEventID else { return }
        revision += 1
        patch(event)
        // Partial records never invent a preview. A complete snapshot reconciles every entity.
        await refresh()
        guard valid(scope), !inaccessible else { return }
        if ["message.created", "execution.queued"].contains(event.type) || event.type.hasPrefix("execution.") {
            lastEventID = max(lastEventID, event.id)
        }
    }
    private func patch(_ event: AskEvent) {
        func decode<T: Decodable>(_ value: AskValue, as type: T.Type) -> T? {
            guard let data = try? JSONEncoder().encode(value) else { return nil }
            return try? JSONDecoder().decode(type, from: data)
        }
        if let message = decode(event.payload["message"], as: AskMessage.self), message.conversationId == conversation?.id {
            merge(message, into: &messages); messages.sort { $0.seq < $1.seq }
        }
        if let execution = decode(event.payload["execution"], as: AskExecution.self), execution.conversationId == conversation?.id {
            mergeExecution(execution)
        }
        if event.type.hasPrefix("activity."),
           let activity = decode(event.payload["activity"], as: AskActivity.self), activity.conversationId == conversation?.id {
            if let index = activities.firstIndex(where: { $0.id == activity.id }) {
                activities[index] = activity
            } else {
                activities.append(activity)
            }
        }
        if let message = decode(event.payload["decisionMessage"], as: AskMessage.self), message.conversationId == conversation?.id {
            merge(message, into: &messages); messages.sort { $0.seq < $1.seq }
        }
        if event.type.hasPrefix("approval."), event.payload["proposal"] != .null {
            let value = event.payload["proposal"]
            if let data = try? JSONEncoder().encode(value) {
                if (try? AskV2Wire.validate(value, kind: "proposal")) != nil,
                   let proposal = try? JSONDecoder().decode(AskProposal.self, from: data), proposal.conversationId == conversation?.id {
                    mergeProposal(proposal)
                } else if (try? AskV2Wire.validate(value, kind: "minimal")) != nil,
                          let receipt = try? JSONDecoder().decode(AskMinimalReceipt.self, from: data) {
                    mergeSafeReceipt(receipt, conversationID: event.conversationId, executionID: event.executionId)
                }
            }
        }
        if event.type == "approval.action_started", let id = event.payload["proposalId"].string,
           proposals.contains(where: { $0.id == id && $0.executionId == event.executionId }) {
            transientRunningProposals.insert(id)
        }
        if let id = event.payload["executionId"].string,
           let index = executions.firstIndex(where: { $0.id == id }) {
            if let status = event.payload["status"].string { executions[index].status = status }
            if let requested = event.payload["cancelRequestedAt"].string { executions[index].cancelRequestedAt = requested }
            if event.payload.object.keys.contains("error") { executions[index].error = event.payload["error"].string }
            executions[index].updatedAt = event.createdAt
        }
        if let id = event.payload["proposalId"].string,
           let index = proposals.firstIndex(where: { $0.id == id }),
           let status = event.payload["status"].string, status != "pending" {
            proposals[index].status = status
            if let code = event.payload["code"].string {
                if proposals[index].isV2 {
                    proposals[index].actionStatus = "skipped"
                } else { proposals[index].result = .object(["code": .string(code)]) }
            }
        }
        // Unknown/new activity/proposal/artifact payloads omit fields; refresh supplies the full safe entity.
    }

    private func checkIdentity() -> Bool {
        guard let current = api.identity, current == identity else { revoke(); return false }
        return true
    }
    private func valid(_ scope: UUID) -> Bool { scope == generation && checkIdentity() }
    private func revoke(keepingNotice: Bool = false) {
        observationEpoch = UUID()
        let sameActor = api.identity == identity && identity != nil
        let handles = sameActor ? receiptHandles : []
        if !sameActor { safeReceipts = []; receiptHandles = [] }
        if let identity { journal.remove(identity: identity, briefID: briefID) }
        observingTask?.cancel(); observingTask = nil
        generation = UUID(); revision += 1
        closeFile()
        conversation = nil; messages = []; executions = []; activities = []; proposals = []; artifacts = []; pending = []
        draft = ""; initialQuestionText = nil; initialQuestionID = nil; initialQuestionSource = nil; initialQuestionContext = nil
        sendingIDs = []; decidingIDs = []; cancellingIDs = []
        inaccessible = true; isConnected = false; isLoading = false; isDownloading = false; synchronizing = false
        hasCompletedInitialRefresh = false
        errorKey = "ask.private.inaccessible"
        if !keepingNotice { noticeKey = nil }
        supportsApprovalV2 = false
        attachmentCapability = nil
        draftAttachments = []
        draftAttachmentRequestID = nil
        AskAttachmentProcessor.removeAllTempFiles()
        transientRunningProposals = []
        decisionOutbox = handles
        if sameActor && !handles.isEmpty {
            persistPending()
            Task { for item in handles { await self.reconcileReceipt(item) } }
        }
    }
    private func handle(_ error: Error, scope: UUID) {
        guard valid(scope), !Task.isCancelled, !(error is CancellationError) else { return }
        let error = error as? AskClientError ?? .transport
        if error == .unauthorized { revoke(); onUnauthorized() }
        else if error == .inaccessible || error == .server("source_access_revoked") { revoke() }
        else { errorKey = error.messageKey }
    }
    private func reconcilePending() {
        let resolved = pending.filter { item in
            executions.contains { execution in
                execution.requestId == item.id && execution.conversationId == conversation?.id
                    && (!isAgentContext || execution.sourceBriefId == item.sourceBriefId)
                    && messages.contains { $0.id == execution.messageId && $0.conversationId == execution.conversationId && $0.text == item.text }
            }
        }
        let ids = Set(resolved.map(\.id))
        for item in resolved where draft.trimmingCharacters(in: .whitespacesAndNewlines) == (item.composerDraft ?? item.text) { draft = "" }
        if let id = initialQuestionID, ids.contains(id) {
            initialQuestionText = nil; initialQuestionID = nil; initialQuestionSource = nil; initialQuestionContext = nil
        }
        pending.removeAll { ids.contains($0.id) }
        persistPending()
    }
    @discardableResult private func persistPending() -> Bool {
        guard let identity else { return false }
        do {
            try journal.save(AskPendingJournal.Entry(pending: pending, initialText: initialQuestionText, initialID: initialQuestionID, decisions: decisionOutbox, receiptHandles: receiptHandles, initialSourceBriefId: initialQuestionSource, initialConversationId: initialQuestionContext),
                             identity: identity, briefID: briefID)
            return true
        } catch {
            errorKey = "ask.private.outboxUnavailable"
            return false
        }
    }
    private func validateScope(_ page: AskSnapshot) throws {
        let id = page.conversation.id
        guard page.messages.allSatisfy({ $0.conversationId == id }),
              page.executions.allSatisfy({ $0.conversationId == id }),
              page.activities.allSatisfy({ $0.conversationId == id }),
              page.proposals.allSatisfy({ $0.conversationId == id }),
              page.artifacts.allSatisfy({ $0.conversationId == id }),
              page.events.allSatisfy({ $0.conversationId == id }) else { throw AskClientError.protocolMismatch }
    }
    private func mergeSafeReceipt(_ receipt: AskMinimalReceipt, conversationID: String, executionID: String?) {
        guard receipt.conversationId == conversationID, receipt.executionId == executionID,
              receiptHandles.contains(where: { $0.proposalId == receipt.id && $0.conversationId == conversationID && $0.executionId == executionID }) else { return }
        if let old = safeReceipts.first(where: { $0.id == receipt.id }), old.version > receipt.version { return }
        merge(receipt, into: &safeReceipts)
    }

    private func mergeProposal(_ proposal: AskProposal) {
        if ["succeeded", "failed", "skipped"].contains(proposal.actionStatus ?? "") { transientRunningProposals.remove(proposal.id) }
        if let old = proposals.first(where: { $0.id == proposal.id }), (old.version ?? 0) > (proposal.version ?? 0) { return }
        merge(proposal, into: &proposals)
    }
    private func mergeExecution(_ execution: AskExecution) {
        if let old = executions.first(where: { $0.id == execution.id }) {
            if old.updatedAt > execution.updatedAt { return }
            if ["completed", "failed", "cancelled"].contains(old.status) && execution.active { return }
        }
        merge(execution, into: &executions)
    }

    private func unique<T: Identifiable>(_ values: [T]) -> [T] where T.ID: Hashable {
        var output: [T] = []
        for value in values { merge(value, into: &output) }
        return output
    }
    private func merge<T: Identifiable>(_ value: T, into values: inout [T]) where T.ID: Hashable {
        if let index = values.firstIndex(where: { $0.id == value.id }) { values[index] = value }
        else { values.append(value) }
    }
}
