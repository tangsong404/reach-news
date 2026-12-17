import SwiftUI

/// The empty state: the octopus at 80pt, the title, the spec's subtitle and
/// three suggestions. Tapping a suggestion sends it directly (user decision
/// Q8) — it never fills the composer.
struct AskEmptyState: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    var isGeneralAgent = false
    var onSendSuggestion: (String) -> Void

    var body: some View {
        VStack(alignment: .center, spacing: 16) {
            AskAgentAvatar(size: 80, identifier: "ask-empty-mascot")
            VStack(alignment: .center, spacing: 6) {
                Text(L10n.string(isGeneralAgent ? "agent.empty" : "ask.private.empty", locale: locale))
                    .font(typography.body(17))
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.ink)
                Text(L10n.string(isGeneralAgent ? "agent.emptySubtitle" : "ask.empty.subtitle", locale: locale))
                    .font(typography.body(14))
                    .foregroundStyle(Palette.inkSecondary)
            }
            .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(1...3, id: \.self) { index in
                    Button {
                        onSendSuggestion(L10n.string(isGeneralAgent ? "agent.suggestion.\(index)" : "ask.empty.suggestion.\(index)", locale: locale))
                    } label: {
                        Text(L10n.string(isGeneralAgent ? "agent.suggestion.\(index)" : "ask.empty.suggestion.\(index)", locale: locale))
                            .font(typography.body(14))
                            .foregroundStyle(Palette.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.plain)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5)
                    )
                    .accessibilityIdentifier("ask-empty-suggestion-\(index)")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 32)
    }
}

/// Placeholder rows shown while the first snapshot refresh has not
/// completed, so the page never flashes an empty state mid-load.
struct AskLoadingSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Palette.line)
                .frame(width: 180, height: 44)
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Palette.line)
                .frame(width: 240, height: 64)
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Palette.line)
                .frame(width: 120, height: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(0.6)
        .padding(.top, 8)
        .accessibilityHidden(true)
    }
}
