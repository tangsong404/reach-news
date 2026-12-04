import SwiftUI

/// Floating header: the octopus avatar above, the robot name in a pill below.
/// (User decision Q2: the vertical layout follows lowu's own identity
/// display — circular avatar on top, name in a pill below — not the spec's
/// horizontal capsule.)
///
/// Round 2: the avatar is 44pt (was 28pt) and the whole header floats as
/// one native liquid-glass panel, so it reads clearly larger and has the
/// system glass feel instead of a flat pill under a tiny icon.
///
/// The header is not a button: it does nothing when tapped. The avatar is
/// hidden from VoiceOver so the name is read once; the name keeps its own
/// identifier so UI tests can find it.
struct AskHeader: View {
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    var body: some View {
        VStack(spacing: 6) {
            AskAgentAvatar(size: 44)
                .accessibilityHidden(true)
            Text(L10n.string("ask.agent.name", locale: locale))
                .font(typography.label(15))
                .fontWeight(.semibold)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .accessibilityIdentifier("ask-agent-name")
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-header")
    }
}
