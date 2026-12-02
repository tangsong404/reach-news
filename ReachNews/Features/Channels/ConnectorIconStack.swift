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
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @AppTypography private var typography

    var body: some View {
        NavigationStack {
            List(items) { item in
                HStack(spacing: 12) {
                    CollectorIconView(iconURLPath: item.iconURLPath, origin: env.session.resolvedBaseURL)
                    Text(item.name)
                        .font(typography.body(16))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityIdentifier("connector-source-\(item.id)")
                .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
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
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
