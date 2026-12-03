import SwiftUI

/// The object carried into Ask from elsewhere — today, one brief.
/// Phase 1 is display-only: the chip shows the reference and can be
/// removed, but the send request does not carry the field yet.
struct AskContextRef: Identifiable, Equatable, Hashable {
    enum Kind: String { case brief /*, channel, artifact — reserved */ }
    let id: String          // Stable id, e.g. brief.id
    let kind: Kind
    let title: String       // Display only, from the local Brief.title
    var href: String?       // Server reference address; nil for now
}

/// The removable reference chip above the composer capsule: a doc icon,
/// the title on one truncated line, and an x to remove it. Removing it
/// only affects the local UI in Phase 1 — the request does not carry the
/// reference yet, so no copy promises that it was cited.
struct AskContextChip: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    let ref: AskContextRef
    var onRemove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "doc.text")
                .font(.system(size: 12))
                .foregroundStyle(Palette.inkSecondary)
            Text(ref.title)
                .font(typography.label(13))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .truncationMode(.tail)
            Button { onRemove() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Palette.inkSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("ask.context.remove", locale: locale))
            .accessibilityIdentifier("ask-context-chip-remove")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
        )
        .overlay(
            Capsule()
                .stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5)
        )
        .accessibilityIdentifier("ask-context-chip")
        .accessibilityElement(children: .contain)
    }
}
