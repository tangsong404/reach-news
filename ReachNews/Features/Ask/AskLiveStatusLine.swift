import SwiftUI

/// The status at a turn's tail. While the execution is active (queued or
/// running) it is an animated three-dot typing indicator — no status text,
/// no stop affordance. A terminal failed/cancelled execution keeps a short
/// error line (error reasons are required by the repo conventions).
///
/// The dots highlight one at a time on a 0.4s step, the cadence the old
/// three-dot progress used. With Reduce Motion they stay static.
struct AskLiveStatusLine: View {
    @Environment(\.appLocale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppTypography private var typography

    let status: AskLiveStatus

    @State private var phase = 0

    var body: some View {
        if status.isTerminal {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle")
                    .font(.system(size: 14))
                Text(L10n.string(status.key, locale: locale))
                    .font(typography.label(14))
                    .lineLimit(1)
            }
            .foregroundStyle(Palette.inkSecondary)
            .padding(.leading, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("ask-live-status")
        } else {
            HStack(alignment: .top, spacing: 0) {
                AskAssistantBubble {
                    HStack(spacing: 6) {
                        ForEach(0..<3, id: \.self) { index in
                            Circle()
                                .fill(Palette.inkSecondary)
                                .frame(width: 6, height: 6)
                                .opacity(dotOpacity(index))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L10n.string(status.key, locale: locale))
                    .accessibilityIdentifier("ask-reply-dots")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("ask-status-bubble")
                Spacer(minLength: 48)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ask-live-status")
            .task(id: reduceMotion) {
                guard !reduceMotion else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(0.4))
                    guard !Task.isCancelled else { return }
                    phase = (phase + 1) % 3
                }
            }
        }
    }

    private func dotOpacity(_ index: Int) -> Double {
        if reduceMotion { return 1 }
        return phase == index ? 1 : 0.35
    }
}
