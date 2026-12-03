import SwiftUI

/// The Ask page, rendered from the timeline model: one turn at a time, with
/// the status line and reply actions attached to the turn they belong to.
///
/// The navigation bar is hidden; the top is a floating vertical header
/// (octopus avatar above, the name "可及" in a pill below — user decision
/// Q2) with a custom back button at the leading edge. Content scrolls
/// underneath it and fades out at the top edge.
struct AskView: View {
    let brief: Brief
    @State var store: AskConversationStore
    var initialQuestion: String?
    var initialRequestID: String? = nil
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var browser: InAppBrowserDestination?
    @State private var atBottom = true
    @State private var hasNewMessages = false
    @State private var visibleMessageCount = 80
    @State private var activated = false
    @AppTypography private var typography

    var body: some View {
        VStack(spacing: 0) {
            if store.inaccessible {
                MessageStateView(title: L10n.string(store.noticeKey ?? "ask.private.inaccessible", locale: locale),
                                 message: nil, kind: .empty)
                Button(L10n.string("common.retry", locale: locale)) { Task { await store.refreshSafeReceipts() } }
            } else {
                conversation
                composer
            }
        }
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .task {
            guard !activated else { return }
            activated = true
            await store.activate(initialQuestion: initialQuestion, requestID: initialRequestID)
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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-view")
    }

    private var timelineItems: [AskTimelineItem] {
        AskTimelineBuilder.build(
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
                briefChannelID: brief.channelID,
                visibleMessageCount: visibleMessageCount,
                approveLabel: L10n.string("ask.v2.allow", locale: locale),
                rejectLabel: L10n.string("ask.private.reject", locale: locale)
            ),
            canDecide: { proposal, date in store.canDecide(proposal, at: date) }
        )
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
        ZStack {
            AskHeader()
            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("ask.nav.back", locale: locale))
                Spacer()
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .frame(height: 86, alignment: .top)
        .background(
            LinearGradient(
                colors: [
                    Theme.canvas(for: env.appearance.style, mode: env.appearance.mode),
                    Theme.canvas(for: env.appearance.style, mode: env.appearance.mode).opacity(0),
                ],
                startPoint: .top, endPoint: .bottom
            )
        )
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ZStack {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if store.isLoading { LoadingLine(text: L10n.string("common.loading", locale: locale)) }
                        if let error = store.errorKey {
                            InlineNotice(text: L10n.string(error, locale: locale), kind: .error)
                            Button(L10n.string("common.retry", locale: locale)) { Task { await store.activate() } }
                        }
                        if timelineItems.isEmpty && !store.isLoading && store.errorKey == nil {
                            Text(L10n.string("ask.private.empty", locale: locale))
                                .font(typography.body(15)).foregroundStyle(Palette.inkSecondary)
                        }
                        ForEach(timelineItems) { item in
                            timelineRow(for: item, proxy: proxy)
                        }
                        Color.clear.frame(height: 1).id("ask-bottom")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 86)
                    .padding(.bottom, 8)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollEdgeEffectStyle(.soft)
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.visibleRect.maxY >= geometry.contentSize.height - 32
                } action: { _, nearBottom in
                    atBottom = nearBottom
                    if nearBottom { hasNewMessages = false }
                }
                .onChange(of: timelineSignature) { old, _ in
                    if old.isEmpty || atBottom {
                        if reduceMotion { proxy.scrollTo("ask-bottom", anchor: .bottom) }
                        else { withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo("ask-bottom", anchor: .bottom) } }
                    } else { hasNewMessages = true }
                }

                topBar
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                if hasNewMessages {
                    Button(L10n.string("ask.private.newMessages", locale: locale)) {
                        proxy.scrollTo("ask-bottom", anchor: .bottom); hasNewMessages = false
                    }
                    .font(typography.label(12)).padding(8)
                    .background(Theme.surface(for: env.appearance.style, mode: env.appearance.mode), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 12)
                }
            }
        }
    }

    @ViewBuilder
    private func timelineRow(for item: AskTimelineItem, proxy: ScrollViewProxy) -> some View {
        switch item {
        case .user(let message):
            AskUserBubble(text: message.text)
                .id(message.id)
        case .assistant(let message):
            AskAssistantDocument(message: message) { url in browser = InAppBrowserDestination(validating: url) }
                .id(message.id)
        case .replyActions(_, let messageID, let text):
            AskReplyActions(messageID: messageID, text: text)
        case .question(let model):
            AskQuestionCard(model: model, store: store, briefChannelID: brief.channelID, onStop: {
                if let execution = store.executions.first(where: { $0.id == model.executionID }) {
                    Task { await store.cancel(execution) }
                }
            })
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
            AskLiveStatusLine(status: status, onStop: {
                if let execution = store.executions.first(where: { $0.id == status.executionID }) {
                    Task { await store.cancel(execution) }
                }
            })
        case .pending(let item):
            AskPendingBubble(item: item, sending: store.sendingIDs.contains(item.id)) {
                Task { await store.retry(item) }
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

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if store.draft.isEmpty {
                    Text(L10n.string(store.hasWork ? "ask.private.composerWorking" : "ask.private.composer", locale: locale))
                        .font(typography.body(15)).foregroundStyle(Palette.inkTertiary)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                AskComposerTextView(text: $store.draft,
                                    placeholder: L10n.string(store.hasWork ? "ask.private.composerWorking" : "ask.private.composer", locale: locale),
                                    fontSize: typography.scaledSize(15))
                    .accessibilityIdentifier("ask-composer-field")
            }
            .background(Theme.surface(for: env.appearance.style, mode: env.appearance.mode), in: RoundedRectangle(cornerRadius: 15))
            if let running = store.running {
                Button { Task { await store.cancel(running) } } label: {
                    Image(systemName: "stop.fill").frame(width: 44, height: 44)
                }
                .disabled(store.cancellingIDs.contains(running.id) || running.cancelRequestedAt != nil)
                .accessibilityLabel(L10n.string("ask.private.stop", locale: locale))
                .accessibilityIdentifier("ask-stop")
            }
            Button { Task { await store.send() } } label: {
                Image(systemName: "arrow.up").frame(width: 44, height: 44)
                    .background(store.canSend ? env.appearance.accent : Theme.surface(for: env.appearance.style, mode: env.appearance.mode), in: Circle())
                    .foregroundStyle(store.canSend ? Palette.canvas : Palette.inkTertiary)
            }
            .disabled(!store.canSend)
            .accessibilityLabel(L10n.string("ask.composer.send", locale: locale))
            .accessibilityIdentifier("ask-composer-send")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
    }
}
