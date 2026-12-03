import SwiftUI

/// Floating header: the octopus avatar above, the robot name in a pill below.
/// (User decision Q2: the vertical layout follows lowu's own identity
/// display — circular avatar on top, name in a pill below — not the spec's
/// horizontal capsule.)
///
/// The header is not a button: it does nothing when tapped. The avatar is
/// hidden from VoiceOver so the name is read once; the name keeps its own
/// identifier so UI tests can find it.
struct AskHeader: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    var body: some View {
        VStack(spacing: 6) {
            AskAgentAvatar(size: 28)
                .accessibilityHidden(true)
            Text(L10n.string("ask.agent.name", locale: locale))
                .font(typography.label(15))
                .fontWeight(.semibold)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                )
                .overlay(
                    Capsule()
                        .stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
                .accessibilityIdentifier("ask-agent-name")
                .accessibilityAddTraits(.isHeader)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-header")
    }
}
