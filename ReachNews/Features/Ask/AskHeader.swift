import SwiftUI
import UIKit

/// The stable owner host keeps this button alive while context content changes.
struct AskIdentityButton: View {
    var onManage: () -> Void
    @Environment(\.appLocale) private var locale

    var body: some View {
        Button {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            onManage()
        } label: {
            ZStack { AskHeader().allowsHitTesting(false) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("ask.agent.name", locale: locale) + ", " + L10n.string("agent.manage", locale: locale))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("agent-settings-entry")
    }
}

/// Pure visual identity. The enclosing management Button owns accessibility
/// and its action/identifier; the label must not replace that interactive node.
struct AskHeader: View {
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    var body: some View {
        HStack(spacing: 8) {
            AskAgentAvatar(size: 44)
                .accessibilityHidden(true)
            Text(L10n.string("ask.agent.name", locale: locale))
                .font(typography.label(15))
                .fontWeight(.semibold)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 0)
                .padding(.vertical, 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .glassEffect(.regular, in: Capsule())
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}
