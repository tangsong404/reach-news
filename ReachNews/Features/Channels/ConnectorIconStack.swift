import SwiftUI

/// Compact source preview. Later icons overlap earlier ones without hiding their identity entirely.
struct ConnectorIconStack: View {
    let items: [ConnectorDisplayItem]
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        HStack(spacing: -4) {
            ForEach(Array(items.prefix(4))) { item in
                CollectorIconView(iconURLPath: item.iconURLPath, origin: env.session.resolvedBaseURL, size: 14)
                    .padding(1)
                    .background(Theme.surface(for: env.appearance.style, mode: env.appearance.mode),
                                in: RoundedRectangle(cornerRadius: 4))
                    .overlay {
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(Palette.lineStrong, lineWidth: 1)
                    }
                    .accessibilityHidden(true)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(items.map(\.name).joined(separator: ", "))
        .accessibilityValue(Text("\(items.count)"))
    }
}

/// Uses only the passed snapshot, never looks up a channel to infer a brief's historical sources.
struct ConnectorListSheet: View {
    let items: [ConnectorDisplayItem]
    @State private var links: BriefConnectorLinksStore?
    @State private var expandedID: String?
    @State private var browserDestination: InAppBrowserDestination?

    init(items: [ConnectorDisplayItem], links: BriefConnectorLinksStore? = nil) {
        self.items = items
        self._links = State(initialValue: links)
    }
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @AppTypography private var typography

    var body: some View {
        NavigationStack {
            List(items) { item in
                VStack(alignment: .leading, spacing: 4) {
                    if links != nil {
                    Button {
                        expandedID = expandedID == item.id ? nil : item.id
                        if expandedID == item.id {
                            Task { await links?.load(connectorID: item.id) }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CollectorIconView(iconURLPath: item.iconURLPath, origin: env.session.resolvedBaseURL)
                            Text(item.name)
                                .font(typography.body(16)).foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: expandedID == item.id ? "chevron.up" : "chevron.down")
                                .font(.system(size: 11)).foregroundStyle(Palette.inkTertiary)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("connector-source-\(item.id)")
                    if expandedID == item.id, let links {
                        sourceLinks(item.id, store: links)
                            .padding(.bottom, 4)
                    }
                    } else {
                        HStack(spacing: 10) {
                            CollectorIconView(iconURLPath: item.iconURLPath, origin: env.session.resolvedBaseURL)
                            Text(item.name).font(typography.body(16)).foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("connector-source-\(item.id)")
                    }
                }
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 44)
            .overlay {
                if items.isEmpty {
                    Text(L10n.string("channel.connectors.empty", locale: locale))
                        .font(typography.body(14)).foregroundStyle(Palette.inkSecondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
            .navigationTitle(L10n.string("collector.sources", locale: locale))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.string("common.done", locale: locale)) { dismiss() }
                }
            }
            .accessibilityIdentifier("connector-source-list")
        }
        .fullScreenCover(item: $browserDestination) { destination in
            InAppBrowser(url: destination.url).ignoresSafeArea()
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private func sourceLinks(_ connectorID: String, store: BriefConnectorLinksStore) -> some View {
        let ids = store.brief.materialIDs(connectorID: connectorID)
        if ids.isEmpty {
            Text(L10n.string("brief.sources.empty", locale: locale))
                .font(typography.body(13)).foregroundStyle(Palette.inkSecondary)
        }
        ForEach(ids, id: \.self) { id in
            if let material = store.materials[id] {
                Button { browserDestination = InAppBrowserDestination(url: material.url) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(material.title).font(typography.body(14)).foregroundStyle(env.appearance.accent)
                        Text(material.host).font(typography.label(11)).foregroundStyle(Palette.inkTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 3)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("connector-link-\(id)")
            } else if store.failedIDs.contains(id) {
                HStack {
                    Text(L10n.string("brief.sources.failed", locale: locale)).font(typography.body(13))
                    Spacer(minLength: 8)
                    Button(L10n.string("common.retry", locale: locale)) {
                        Task { await store.retry(id: id, connectorID: connectorID) }
                    }
                    .accessibilityIdentifier("connector-link-retry-\(id)")
                }
            } else {
                ProgressView().accessibilityLabel(L10n.string("common.loading", locale: locale))
            }
        }
    }
}
