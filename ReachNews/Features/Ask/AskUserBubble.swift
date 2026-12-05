import SwiftUI

/// The user's own message, right-aligned in the theme accent color.
/// (User decision Q13: the bubble follows the theme tint; the text color is
/// `onAccent`, which prefers the canvas color and falls back to black/white
/// only when contrast would drop below 4.5:1 — verified for all 24
/// tint × light/dark combinations in AskThemeContrastTests.)
struct AskUserBubble: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.colorScheme) private var colorScheme
    @AppTypography private var typography

    let text: String
    var messageID: String? = nil
    var onSelectText: (() -> Void)? = nil
    var onReply: (() -> Void)? = nil

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Text(text)
                .font(typography.body(16))
                .foregroundStyle(env.appearance.onAccent(for: env.appearance.tint, scheme: colorScheme))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(env.appearance.accent)
                )
                .contentShape(Rectangle())
                .contextMenu { AskReplyActions(messageID: messageID ?? "user-message", text: text, onSelectText: onSelectText, onReply: onReply) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("ask-bubble-user")
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// A message that is still sending: 60% opaque, with a small footnote and a
/// retry control. The text is the message itself, not an error — the footnote
/// is the only copy.
struct AskPendingBubble: View {
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    let item: AskPendingMessage
    let sending: Bool
    var onSelectText: (() -> Void)? = nil
    var onReply: (() -> Void)? = nil
    var onRetry: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            AskUserBubble(text: item.text, messageID: item.id, onSelectText: onSelectText, onReply: onReply)
                .opacity(0.6)
            HStack(spacing: 8) {
                Text(L10n.string(sending ? "ask.private.sending" : "ask.private.unsent", locale: locale))
                    .font(typography.label(11))
                    .foregroundStyle(Palette.inkTertiary)
                if !sending {
                    Button {
                        onRetry()
                    } label: {
                        Text(L10n.string("common.retry", locale: locale))
                            .font(typography.label(11))
                            .fontWeight(.semibold)
                    }
                    .accessibilityIdentifier("ask-pending-retry-\(item.id)")
                    .buttonStyle(.plain)
                }
            }
        }
        .accessibilityIdentifier("ask-pending-\(item.id)")
    }
}
