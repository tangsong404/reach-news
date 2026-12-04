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
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var browser: InAppBrowserDestination?
    @State private var atBottom = true
    @State private var hasNewMessages = false
    @State private var visibleMessageCount = 80
    @State private var activated = false
    @State private var floatingHeaderHeight: CGFloat = 60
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.inaccessible {
                AskComposerBar(store: store, contextRef: brief.map { AskContextRef(id: $0.id, kind: .brief, title: $0.title) }, onContextRemoved: { sourceRemoved = true }, sourceBriefID: brief?.id)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
            }
        }
        .overlay(alignment: .top) {
            if !store.inaccessible {
                topBar
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                        floatingHeaderHeight = height
                    }
                    .allowsHitTesting(false)
            }
        }
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .dismissKeyboardOnBackgroundTap()
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(isRootAgent ? .visible : .hidden, for: .tabBar)
        .task {
            guard !activated else { return }
            activated = true
            await store.activate(initialQuestion: initialQuestion, requestID: initialRequestID, sourceBriefID: sourceRemoved ? nil : brief?.id)
            if initialQuestion != nil { onInitialQuestionHandled() }
        }
        .onDisappear { store.suspendObservation(); store.closeFile(); activated = false }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.activate() } }
            else { store.suspendObservation() }
        }
        .onChange(of: env.session.session?.token) { _, _ in store.validateIdentity() }
        .onChange(of: env.session.resolvedBaseURL) { _, _ in store.validateIdentity() }
        .onChange(of: store.inaccessible) { _, revoked in
            if revoked { browser = nil }
        }
        .sheet(isPresented: Binding(get: { store.fileText != nil }, set: { if !$0 { store.closeFile() } })) {
            AskFilePreview(store: store)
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
        AskHeader()
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 4)
            .fixedSize(horizontal: true, vertical: true)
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
                    .padding(.bottom, 8)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: timelineSignature)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectStyle(.soft, for: .bottom)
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
                    if old.isEmpty || atBottom {
                        if reduceMotion { proxy.scrollTo("ask-bottom", anchor: .bottom) }
                        else { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("ask-bottom", anchor: .bottom) } }
                    } else { hasNewMessages = true }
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
                    .padding(.bottom, 12)
                }
            }
        }
    }

    @ViewBuilder
    private func timelineRow(for item: AskTimelineItem, proxy: ScrollViewProxy) -> some View {
        switch item {
        case .user(let message):
            AskUserBubble(text: message.text, messageID: message.id)
                .id(message.id)
        case .assistant(let message):
            AskAssistantDocument(message: message, usesMessageIdentity: store.isAgentContext) { url in browser = InAppBrowserDestination(validating: url) }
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
            AskPendingBubble(item: item, sending: store.sendingIDs.contains(item.id)) {
                Task { await store.retry(item) }
            }
            .contextMenu {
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
}
