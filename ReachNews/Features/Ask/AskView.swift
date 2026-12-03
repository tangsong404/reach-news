import SwiftUI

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
    @State private var showsSources = false
    @State private var browser: InAppBrowserDestination?
    @State private var atBottom = true
    @State private var hasNewMessages = false
    @State private var visibleMessageCount = 80
    @State private var activated = false
    @FocusState private var composerFocused: Bool
    @AppTypography private var typography

    var body: some View {
        VStack(spacing: 0) {
            if !store.inaccessible { contextHeader }
            if store.inaccessible {
                MessageStateView(title: L10n.string(store.noticeKey ?? "ask.private.inaccessible", locale: locale),
                                 message: nil, kind: .empty)
                Button(L10n.string("common.retry", locale: locale)) { Task { await store.refreshSafeReceipts() } }
            } else {
                conversation
                composer
            }
        }
        .background(Palette.askBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { AskAgentAvatar() }

        }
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
            if revoked { showsSources = false; browser = nil }
        }
        .sheet(isPresented: Binding(get: { store.fileText != nil }, set: { if !$0 { store.closeFile() } })) {
            AskFilePreview(store: store)
        }
        .sheet(isPresented: $showsSources) {
            ConnectorListSheet(items: brief.connectorDisplayItems, links: env.makeConnectorLinksStore(brief: brief))
        }
        .fullScreenCover(item: $browser) { InAppBrowser(url: $0.url).ignoresSafeArea() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-view")
    }

    private var contextHeader: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button { dismiss() } label: {
                Text(brief.title).font(typography.label(13)).foregroundStyle(Palette.inkSecondary)
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                if !brief.connectorDisplayItems.isEmpty {
                    Button { showsSources = true } label: { ConnectorIconStack(items: brief.connectorDisplayItems) }
                        .buttonStyle(.plain).frame(minHeight: 32)
                        .accessibilityIdentifier("ask-brief-sources")
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }
    private var timelineSignature: String {
        store.messages.map { $0.id }.joined(separator: "|")
            + store.proposals.map { $0.id + $0.status + ($0.actionStatus ?? "") }.joined(separator: "|")
            + store.artifacts.map { $0.id }.joined(separator: "|")
    }
    private var conversation: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if store.isLoading { LoadingLine(text: L10n.string("common.loading", locale: locale)) }
                        if let error = store.errorKey {
                            InlineNotice(text: L10n.string(error, locale: locale), kind: .error)
                            Button(L10n.string("common.retry", locale: locale)) { Task { await store.activate() } }
                        }
                        if store.messages.isEmpty && store.pending.isEmpty && !store.isLoading && store.errorKey == nil {
                            Text(L10n.string("ask.private.empty", locale: locale))
                                .font(typography.body(15)).foregroundStyle(Palette.inkSecondary)
                        }
                        if store.messages.count > visibleMessageCount {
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
                        ForEach(Array(store.messages.suffix(visibleMessageCount))) { message in
                            AskMessageRow(message: message) { url in browser = InAppBrowserDestination(validating: url) }
                                .id(message.id)
                            if message.role == "user", let execution = store.executions.first(where: {
                                $0.messageId == message.id || (message.kind == "approval_decision" && message.executionId == $0.id)
                            }) {
                                let anchor = store.messages.last { $0.role == "user" && $0.executionId == execution.id }
                                if anchor?.id == message.id {
                                    executionContent(execution, isLatest: message.id == store.messages.last(where: { $0.role == "user" })?.id)
                                }
                            }
                        }
                        ForEach(store.pending) { item in
                            HStack {
                                Spacer(minLength: 32)
                                VStack(alignment: .trailing, spacing: 5) {
                                    Text(item.text).font(typography.body(15)).textSelection(.enabled)
                                        .foregroundStyle(Palette.askUserText).padding(12)
                                        .background(Palette.askUser, in: RoundedRectangle(cornerRadius: 17))
                                    Text(L10n.string(store.sendingIDs.contains(item.id) ? "ask.private.sending" : "ask.private.sendUnknown", locale: locale))
                                        .font(typography.label(11)).foregroundStyle(Palette.inkTertiary)
                                    if !store.sendingIDs.contains(item.id) {
                                        Button(L10n.string("common.retry", locale: locale)) { Task { await store.retry(item) } }
                                    }
                                }
                            }
                        }
                        Color.clear.frame(height: 1).id("ask-bottom")
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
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
                if hasNewMessages {
                    Button(L10n.string("ask.private.newMessages", locale: locale)) {
                        proxy.scrollTo("ask-bottom", anchor: .bottom); hasNewMessages = false
                    }
                    .font(typography.label(12)).padding(8).background(Palette.askSurface, in: Capsule())
                }
            }
        }
    }

    @ViewBuilder private func executionContent(_ execution: AskExecution, isLatest: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if execution.working {
                let activity = store.activities.last { $0.executionId == execution.id && $0.status == "running" }
                if isLatest || activity != nil {
                    AskReplyProgress(textKey: execution.cancelRequestedAt != nil ? "ask.private.stopping" : activity.map { AskActivityPresentation.key(for: $0.toolName) },
                                     waiting: execution.status == "queued")
                } else {
                    Text(L10n.string("ask.private.status.\(execution.status)", locale: locale)).font(typography.label(12))
                }
                if execution.status == "queued" {
                    Button(L10n.string("ask.private.stop", locale: locale)) { Task { await store.cancel(execution) } }
                        .disabled(store.cancellingIDs.contains(execution.id) || execution.cancelRequestedAt != nil)
                        .accessibilityIdentifier("ask-execution-cancel-\(execution.id)")
                }
            } else if ["failed", "cancelled"].contains(execution.status) {
                Text(L10n.string(execution.error == "interrupted" ? "ask.private.interrupted" : "ask.private.status.\(execution.status)", locale: locale))
                    .font(typography.label(12))
            }
            if execution.status == "waiting_approval" {
                Button(L10n.string("ask.private.stop", locale: locale)) { Task { await store.cancel(execution) } }
                    .disabled(store.cancellingIDs.contains(execution.id))
                    .accessibilityIdentifier("ask-execution-cancel-\(execution.id)")
            }
            ForEach(store.activities.filter { $0.executionId == execution.id && $0.status == "failed" }) { activity in
                Text(L10n.string(activity.toolName == "web_search" ? "ask.private.searchUnavailable" : "ask.private.activityFailed", locale: locale))
                    .font(typography.label(12)).foregroundStyle(Palette.failedForeground)
            }
            ForEach(store.proposals.filter { $0.executionId == execution.id }) { proposal in
                AskInlineProposal(brief: brief, proposal: proposal, store: store)
            }
            ForEach(store.artifacts.filter { $0.executionId == execution.id }) { artifact in
                Button { Task { await store.preview(artifact) } } label: {
                    Label(artifact.name, systemImage: "doc.text")
                        .font(typography.body(15)).padding(12)
                        .background(Palette.askBubble, in: RoundedRectangle(cornerRadius: 16))
                }
                .disabled(store.isDownloading).accessibilityIdentifier("ask-file-\(artifact.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-execution-content-\(execution.id)")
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
            .background(Palette.askSurface, in: RoundedRectangle(cornerRadius: 15))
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
                    .background(store.canSend ? env.appearance.accent : Palette.askSurface, in: Circle())
                    .foregroundStyle(store.canSend ? Palette.canvas : Palette.inkTertiary)
            }
            .disabled(!store.canSend)
            .accessibilityLabel(L10n.string("ask.composer.send", locale: locale))
            .accessibilityIdentifier("ask-composer-send")
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Palette.askBackground)
    }
}

private struct AskMessageRow: View {
    @Environment(\.appLocale) private var locale
    let message: AskMessage
    let onURL: (URL) -> Void
    @AppTypography private var typography
    var body: some View {
        HStack(alignment: .top) {
            if message.role == "user" { Spacer(minLength: 32) }
            Group {
                if message.role == "assistant" {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(AskBubbleSplitter.parts(message.text).enumerated()), id: \.offset) { index, part in
                            MarkdownBodyView(markdown: part, onOpenURL: onURL, onTrackHeading: nil, style: .plain)
                                .padding(12).background(Palette.askBubble, in: RoundedRectangle(cornerRadius: 17))
                                .accessibilityIdentifier("ask-assistant-part-\(message.id)-\(index)")
                        }
                    }
                } else {
                    Text(message.text).font(typography.body(15))
                        .foregroundStyle(message.role == "user" ? Palette.askUserText : Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .textSelection(.enabled)
            .contextMenu {
                Button(L10n.string("ask.chat.copyMessage", locale: locale)) {
                    UIPasteboard.general.string = message.text
                }
            }
            .padding(message.role == "user" ? 12 : 0)
            .background(message.role == "user" ? Palette.askUser : Color.clear, in: RoundedRectangle(cornerRadius: 17))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ask-bubble-\(message.role)")
            if message.role != "user" { Spacer(minLength: 20) }
        }
    }
}
