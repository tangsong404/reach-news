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
    @State private var showsWork = false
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
            } else {
                conversation
                composer
            }
        }
        .background(Palette.askBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { NavTitle(text: "Ask") }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsWork = true } label: { Image(systemName: "sidebar.right") }
                    .accessibilityLabel(L10n.string("ask.private.work", locale: locale))
                    .accessibilityIdentifier("ask-work-button")
                    .disabled(store.inaccessible || store.conversation == nil)
            }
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
            if revoked { showsWork = false; showsSources = false; browser = nil }
        }
        .sheet(isPresented: $showsWork, onDismiss: { store.closeFile() }) { AskWorkPanel(brief: brief, store: store) }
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
                Button { showsWork = true } label: {
                    Text(L10n.string(statusKey, locale: locale))
                        .font(typography.label(12)).foregroundStyle(Palette.inkSecondary)
                }
                .buttonStyle(.plain).disabled(store.inaccessible || store.conversation == nil)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }
    private var statusKey: String {
        if !store.pendingProposals.isEmpty { return "ask.private.needsConfirmation" }
        if let running = store.running { return running.cancelRequestedAt == nil ? "ask.private.working" : "ask.private.stopping" }
        if store.executions.contains(where: { $0.status == "queued" }) { return "ask.private.queued" }
        return "ask.private.ready"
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
                        }
                        ForEach(store.pending) { item in
                            HStack {
                                Spacer(minLength: 32)
                                VStack(alignment: .trailing, spacing: 5) {
                                    Text(item.text).font(typography.body(15)).textSelection(.enabled)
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
                .onChange(of: store.messages.last?.id) { old, _ in
                    if old == nil || atBottom {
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
    let message: AskMessage
    let onURL: (URL) -> Void
    @AppTypography private var typography
    var body: some View {
        HStack(alignment: .top) {
            if message.role == "user" { Spacer(minLength: 32) }
            Group {
                if message.role == "assistant" {
                    MarkdownBodyView(markdown: message.text, onOpenURL: onURL, onTrackHeading: nil, style: .plain)
                } else {
                    Text(message.text).font(typography.body(15))
                        .foregroundStyle(message.role == "user" ? Palette.askUserText : Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .textSelection(.enabled)
            .padding(message.role == "user" ? 12 : 0)
            .background(message.role == "user" ? Palette.askUser : Color.clear, in: RoundedRectangle(cornerRadius: 15))
            .accessibilityIdentifier("ask-bubble-\(message.role)")
            if message.role != "user" { Spacer(minLength: 20) }
        }
    }
}
