import SwiftUI

/// The Ask page, rendered from the timeline model: one turn at a time, with
/// the status line and reply actions attached to the turn they belong to.
///
/// The navigation bar is the system one — real system back button, empty
/// title so no "Ask" text appears — and the floating vertical header
/// (octopus avatar above, the name "可及" in a pill below — user decision
/// Q2) sits below it. Content scrolls underneath the header and fades out
/// at the top edge.
struct AskView: View {
    var brief: Brief? = nil
    @State var store: AskConversationStore
    var initialQuestion: String?
    var initialRequestID: String? = nil
    var agentState: AskAgentState? = nil
    var isRootAgent = false
    var onInitialQuestionHandled: () -> Void = {}
    var agentStore: AskAgentStore? = nil
    var onManage: () -> Void = {}
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var browser: InAppBrowserDestination?
    @State private var atBottom = true
    @State private var hasNewMessages = false
    @State private var visibleMessageCount = 80
    @State private var activated = false
    @State private var visible = false
    @State private var floatingHeaderHeight: CGFloat = 60
    @State private var composerHeight: CGFloat = 70
    @State private var quote: AskMessageQuote?
    @State private var selection: AskMessageSelection?
    @State private var focusRequest: UUID?
    @State private var finding = false
    @State private var jumpTarget: String?
    @State private var jumping = false
    @State private var exportFile: AskMarkdownFile?
    @State private var exporting = false
    @State private var toolsError: String?
    @State private var readTask: Task<Void, Never>?
    @State private var sourceRemoved = false
    @State private var discardingPending: AskPendingMessage?
    @AppTypography private var typography

    var body: some View {
        VStack(spacing: 0) {
            if store.inaccessible {
                MessageStateView(title: L10n.string(store.noticeKey ?? "ask.private.inaccessible", locale: locale),
                                 message: nil, kind: .empty)
                Button(L10n.string("common.retry", locale: locale)) { Task { await store.refreshSafeReceipts() } }
            } else {
                conversation
            }
        }
        .overlay(alignment: .bottom) {
            if !store.inaccessible {
                AskComposerBar(store: store, contextRef: brief.map { AskContextRef(id: $0.id, kind: .brief, title: $0.title) },
                               onContextRemoved: { sourceRemoved = true }, sourceBriefID: sourceRemoved ? nil : brief?.id,
                               quote: $quote, focusRequest: focusRequest)
                    .frame(maxWidth: 720)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { composerHeight = $0 }
            }
        }
        .overlay(alignment: .top) {
            if !store.inaccessible {
                topBar
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        floatingHeaderHeight = height
                    }
            }
        }
        .overlay(alignment: .topTrailing) {
            if !store.inaccessible {
                Menu {
                    Button { finding = true } label: { Label(L10n.string("ask.search.title", locale: locale), systemImage: "magnifyingglass") }
                    Button { exportCurrent() } label: { Label(L10n.string("ask.export.chat", locale: locale), systemImage: "square.and.arrow.up") }
                        .disabled(exporting)
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).frame(width: 44, height: 44)
                        .glassEffect(.regular, in: Circle())
                }
                .padding(.trailing, 16).padding(.top, 4)
                .accessibilityLabel(L10n.string("ask.tools.title", locale: locale))
                .accessibilityIdentifier("agent-chat-menu")
            }
        }
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .dismissKeyboardOnBackgroundTap()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(isRootAgent ? .visible : .hidden, for: .tabBar)
        .toolbarBackground(.hidden, for: .tabBar)
        .task {
            guard !activated else { return }
            activated = true
            await store.activate(initialQuestion: initialQuestion, requestID: initialRequestID, sourceBriefID: sourceRemoved ? nil : brief?.id)
            if initialQuestion != nil { onInitialQuestionHandled() }
        }
        .onAppear { visible = true }
        .onDisappear { visible = false; store.suspendObservation(); store.closeFile(); activated = false; readTask?.cancel(); exportFile?.remove(); exportFile = nil }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && visible { Task { await store.activate() } }
            else if phase != .active { store.suspendObservation(); if exportFile == nil { readTask?.cancel() } }
        }
        .onChange(of: env.session.session?.token) { _, _ in store.validateIdentity(); clearTransientContent() }
        .onChange(of: env.session.resolvedBaseURL) { _, _ in store.validateIdentity(); clearTransientContent() }
        .onChange(of: store.inaccessible) { _, revoked in
            if revoked { clearTransientContent() }
        }
        .sheet(isPresented: Binding(get: { store.fileText != nil }, set: { if !$0 { store.closeFile() } })) {
            AskFilePreview(store: store)
        }
        .sheet(item: $selection, onDismiss: { if quote != nil { focusRequest = UUID() } }) { item in
            AskMessageSelectionView(selection: item) { reference in
                guard reference.conversationID == store.conversation?.id else { return }
                quote = reference
            }
        }
        .sheet(isPresented: $finding) {
            if let agentStore { AskConversationSearchView(store: agentStore) { id, context in locate(id, context: context) } }
        }
        .sheet(item: $exportFile, onDismiss: { exportFile?.remove(); exportFile = nil }) { item in
            AskMarkdownShareView(file: item) { item.remove(); if exportFile?.id == item.id { exportFile = nil } }
        }
        .alert(L10n.string(toolsError ?? "service.unsupported", locale: locale), isPresented: Binding(get: { toolsError != nil }, set: { if !$0 { toolsError = nil } })) {
            Button(L10n.string("common.done", locale: locale), role: .cancel) {}
        }
        .fullScreenCover(item: $browser) { InAppBrowser(url: $0.url).ignoresSafeArea() }
        .alert(L10n.string("agent.discardPending", locale: locale), isPresented: Binding(get: { discardingPending != nil }, set: { if !$0 { discardingPending = nil } }), presenting: discardingPending) { item in
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) {}
            Button(L10n.string("agent.discardPending", locale: locale), role: .destructive) { store.discardLocalPending(item) }
        } message: { _ in Text(L10n.string("agent.discardPending.confirm", locale: locale)) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-view")
    }

    private var timelineItems: [AskTimelineItem] {
        var items = AskTimelineBuilder.build(
            AskTimelineInput(
                messages: store.messages,
                executions: store.executions,
                activities: store.activities,
                proposals: store.proposals,
                artifacts: store.artifacts,
                pending: store.pending,
                transientRunningProposals: store.transientRunningProposals,
                decidingIDs: store.decidingIDs,
                supportsApprovalV2: store.supportsApprovalV2,
                briefChannelID: brief?.channelID,
                visibleMessageCount: visibleMessageCount,
                approveLabel: L10n.string("ask.v2.allow", locale: locale),
                rejectLabel: L10n.string("ask.private.reject", locale: locale)
            ),
            canDecide: { proposal, date in store.canDecide(proposal, at: date) }
        )
        items.removeAll { if case .replyActions = $0 { return true }; return false }
        if let state = agentState {
            items.removeAll { if case .status = $0 { return true }; return false }
            if ["queued", "running", "tool_running", "cancelling"].contains(state.phase) {
                items.append(.status(AskLiveStatus(executionID: state.activeExecutionId ?? "agent-status", key: state.phase == "queued" ? "ask.private.queued" : "ask.chat.working", isTerminal: false)))
            } else if state.phase == "error" {
                items.append(.note(id: "agent-error", key: state.lastError == "interrupted" ? "ask.private.interrupted" : "ask.private.status.failed"))
            }
            for artifact in store.artifacts where artifact.executionId == nil { items.append(.artifact(artifact)) }
        }
        return items
    }

    /// Pure: whether the visible rect counts as "at the bottom" for the 80pt
    /// scroll threshold.
    static func isNearBottom(visibleMaxY: CGFloat, contentHeight: CGFloat) -> Bool {
        visibleMaxY >= contentHeight - 80
    }

    private var timelineSignature: String {
        store.messages.map { $0.id }.joined(separator: "|")
            + store.executions.map { $0.id + $0.status + ($0.cancelRequestedAt ?? "") }.joined(separator: "|")
            + store.activities.map { $0.id + $0.status }.joined(separator: "|")
            + store.proposals.map { $0.id + $0.status + ($0.actionStatus ?? "") }.joined(separator: "|")
            + store.artifacts.map { $0.id }.joined(separator: "|")
            + store.pending.map { $0.id }.joined(separator: "|")
    }

    private var topBar: some View {
        Button(action: onManage) { AskHeader() }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.string("ask.agent.name", locale: locale) + ", " + L10n.string("agent.manage", locale: locale))
            .accessibilityAddTraits(.isButton)
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 4)
            .fixedSize(horizontal: true, vertical: true)
            .accessibilityIdentifier("agent-settings-entry")
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ZStack {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if let error = store.errorKey {
                            InlineNotice(text: L10n.string(error, locale: locale), kind: .error)
                            Button(L10n.string("common.retry", locale: locale)) { Task { await store.activate() } }
                        }
                        if timelineItems.isEmpty && store.errorKey == nil {
                            if store.hasCompletedInitialRefresh {
                                AskEmptyState(isGeneralAgent: store.isAgentContext && (brief == nil || sourceRemoved)) { text in
                                    // A non-empty draft is never overwritten:
                                    // the suggestion is appended to it and
                                    // left for the user to send.
                                    if store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                        store.draft = text
                                        Task { await store.send(sourceBriefID: sourceRemoved ? nil : brief?.id) }
                                    } else {
                                        store.draft += "\n" + text
                                    }
                                }
                            } else {
                                AskLoadingSkeleton()
                            }
                        }
                        ForEach(timelineItems) { item in
                            timelineRow(for: item, proxy: proxy)
                        }
                        Color.clear.frame(height: 1).id("ask-bottom")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, floatingHeaderHeight + 8)
                    .padding(.bottom, composerHeight + 12)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: timelineSignature)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectHidden(true, for: .bottom)
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    Self.isNearBottom(visibleMaxY: geometry.visibleRect.maxY, contentHeight: geometry.contentSize.height)
                } action: { _, nearBottom in
                    atBottom = nearBottom
                    if nearBottom { hasNewMessages = false }
                }
                .onChange(of: store.pending.count) { oldCount, newCount in
                    // An own send always scrolls to the bottom, even when the
                    // user had scrolled up: a new pending item only appears
                    // from an own send.
                    if newCount > oldCount {
                        if reduceMotion { proxy.scrollTo("ask-bottom", anchor: .bottom) }
                        else { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("ask-bottom", anchor: .bottom) } }
                    }
                }
                .onChange(of: timelineSignature) { old, _ in
                    if !jumping && (old.isEmpty || atBottom) {
                        if reduceMotion { proxy.scrollTo("ask-bottom", anchor: .bottom) }
                        else { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("ask-bottom", anchor: .bottom) } }
                    } else { hasNewMessages = true }
                }

                Color.clear.frame(width: 0, height: 0)
                    .onChange(of: jumpTarget) { _, target in
                        guard let target else { return }
                        Task { @MainActor in
                            await Task.yield()
                            proxy.scrollTo(target, anchor: .center)
                            jumping = false; jumpTarget = nil; atBottom = false
                        }
                    }

                if hasNewMessages {
                    Button {
                        proxy.scrollTo("ask-bottom", anchor: .bottom); hasNewMessages = false
                    } label: {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                            .frame(width: 44, height: 44)
                            .background(Theme.surface(for: env.appearance.style, mode: env.appearance.mode), in: Circle())
                            .overlay(Circle().stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5))
                            .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.string("ask.scroll.toBottom", locale: locale))
                    .accessibilityIdentifier("ask-scroll-bottom")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, 16)
                    .padding(.bottom, composerHeight + 12)
                }
            }
        }
    }

    @ViewBuilder
    private func timelineRow(for item: AskTimelineItem, proxy: ScrollViewProxy) -> some View {
        switch item {
        case .user(let message):
            AskUserBubble(text: message.text, messageID: message.id,
                          onSelectText: { chooseText(message) }, onReply: { reply(to: message) })
                .id(message.id)
        case .assistant(let message):
            AskAssistantDocument(message: message, usesMessageIdentity: store.isAgentContext,
                                 onSelectText: { chooseText(message) }, onReply: { reply(to: message) }) { url in browser = InAppBrowserDestination(validating: url) }
                .id(message.id)
        case .replyActions:
            EmptyView()
        case .question(let model):
            AskQuestionCard(model: model, store: store, briefChannelID: brief?.channelID ?? "")
        case .artifact(let artifact):
            Button { Task { await store.preview(artifact) } } label: {
                Label(artifact.name, systemImage: "doc.text")
                    .font(typography.body(15)).padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5)
                    )
            }
            .buttonStyle(.plain)
            .disabled(store.isDownloading)
            .accessibilityIdentifier("ask-file-\(artifact.id)")
        case .note(_, let key):
            Text(L10n.string(key, locale: locale))
                .font(typography.label(12)).foregroundStyle(Palette.failedForeground)
        case .status(let status):
            AskLiveStatusLine(status: status)
        case .pending(let item):
            AskPendingBubble(item: item, sending: store.sendingIDs.contains(item.id),
                             onSelectText: { selection = AskMessageSelection(quote: pendingReference(item)) },
                             onReply: { usePendingQuote(item) }) {
                Task { await store.retry(item) }
            }
            .contextMenu {
                AskReplyActions(messageID: item.id, text: item.text,
                                onSelectText: { selection = AskMessageSelection(quote: pendingReference(item)) },
                                onReply: { usePendingQuote(item) })
                if store.isAgentContext && !store.sendingIDs.contains(item.id) {
                    Button(L10n.string("agent.discardPending", locale: locale), role: .destructive) { discardingPending = item }
                }
            }
        case .loadEarlier:
            Button(L10n.string("ask.loadEarlier", locale: locale)) {
                let anchor = store.messages.suffix(visibleMessageCount).first?.id
                visibleMessageCount += 80
                if let anchor {
                    Task { @MainActor in
                        await Task.yield()
                        proxy.scrollTo(anchor, anchor: .top)
                    }
                }
            }
            .font(typography.label(12))
        }
    }
    private func pendingReference(_ item: AskPendingMessage) -> AskMessageQuote {
        AskMessageQuote(conversationID: item.expectedConversationId ?? "", messageID: item.id,
                        title: String(format: L10n.string("ask.quote.title", locale: locale), L10n.string("ask.quote.you", locale: locale)), text: item.text)
    }
    private func usePendingQuote(_ item: AskPendingMessage) {
        let reference = pendingReference(item)
        guard reference.conversationID == store.conversation?.id else { toolsError = "ask.quote.expired"; return }
        quote = reference; focusRequest = UUID()
    }
    private func reference(_ message: AskMessage) -> AskMessageQuote? {
        guard let context = store.conversation?.id, context == message.conversationId, !store.inaccessible else { return nil }
        let author = L10n.string(message.role == "assistant" ? "ask.agent.name" : "ask.quote.you", locale: locale)
        return AskMessageQuote(conversationID: context, messageID: message.id,
                               title: String(format: L10n.string("ask.quote.title", locale: locale), author), text: message.text)
    }
    private func chooseText(_ message: AskMessage) { if let reference = reference(message) { selection = AskMessageSelection(quote: reference) } }
    private func reply(to message: AskMessage) { if let reference = reference(message) { quote = reference; focusRequest = UUID() } }
    private func clearTransientContent() {
        readTask?.cancel(); exportFile?.remove(); exportFile = nil; selection = nil; finding = false; quote = nil; browser = nil
    }
    private func locate(_ id: String, context: String) {
        jumping = true
        readTask?.cancel()
        readTask = Task {
            await store.refresh()
            guard !Task.isCancelled, context == store.conversation?.id, store.messages.contains(where: { $0.id == id }) else { jumping = false; return }
            visibleMessageCount = store.messages.count
            hasNewMessages = false
            jumpTarget = id
        }
    }
    private func exportCurrent() {
        guard let agentStore else { toolsError = "service.unsupported"; return }
        guard !exporting else { return }
        let context = store.conversation?.id
        exporting = true
        readTask?.cancel()
        readTask = Task {
            defer { exporting = false }
            do {
                let record = try await agentStore.readCurrentRecord()
                try Task.checkCancellation()
                guard context == store.conversation?.id, !store.inaccessible else { throw AskChatReadError.changed }
                let text = try record.markdown(title: L10n.string("ask.export.chat", locale: locale),
                                               userLabel: L10n.string("ask.quote.you", locale: locale), assistantLabel: L10n.string("ask.agent.name", locale: locale))
                try Task.checkCancellation()
                agentStore.validateIdentity()
                guard context == agentStore.agent?.activeConversationId, !agentStore.restricted else { throw AskChatReadError.changed }
                exportFile = try AskMarkdownFile(text: text)
            } catch { if !Task.isCancelled && !(error is CancellationError) { toolsError = askFeatureErrorKey(error) } }
        }
    }

}
