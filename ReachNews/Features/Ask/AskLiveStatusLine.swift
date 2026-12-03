import SwiftUI

/// The status line under a turn's last assistant message. Not a bubble: a
/// 14pt label with a 14pt symbol, a leading 16pt indent, and a small stop
/// button while the execution is active (queued or running — user decision
/// Q4: stop must survive on the status line whenever the execution is
/// active, not only while queued).
///
/// The text key passes through a 700ms dwell so fast tool switches do not
/// flicker. The line gently pulses while the execution is working, and
/// stays static with Reduce Motion or once the execution is terminal.
struct AskLiveStatusLine: View {
    @Environment(\.appLocale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppTypography private var typography

    let status: AskLiveStatus
    var onStop: (() -> Void)?

    @State private var dwell = AskStatusDwell()
    @State private var displayedKey: String
    @State private var shimmerOn = false

    init(status: AskLiveStatus, onStop: (() -> Void)? = nil) {
        self.status = status
        self.onStop = onStop
        self._displayedKey = State(initialValue: status.key)
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: status.symbol)
                .font(.system(size: 14))
            Text(L10n.string(displayedKey, locale: locale))
                .font(typography.label(14))
                .lineLimit(1)
                .accessibilityIdentifier("ask-inline-tool-status")
            if status.showsStop, let onStop {
                Button { onStop() } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 12))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("ask.composer.stop", locale: locale))
                .accessibilityIdentifier("ask-execution-cancel-\(status.executionID)")
            }
        }
        .foregroundStyle(Palette.inkSecondary)
        .padding(.leading, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("ask-live-status")
        .accessibilityElement(children: .contain)
        .opacity(shimmerOpacity)
        .task(id: status.key) {
            let now = Date()
            displayedKey = dwell.display(for: status.key, now: now)
            let remaining = dwell.remainingDelay(at: now)
            if remaining > 0 {
                try? await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled else { return }
                displayedKey = dwell.display(for: status.key, now: Date())
            }
        }
        .onAppear {
            guard !reduceMotion, !status.isTerminal else { return }
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                shimmerOn = true
            }
        }
    }

    private var shimmerOpacity: Double {
        guard !reduceMotion, !status.isTerminal else { return 1 }
        return shimmerOn ? 0.55 : 1
    }
}
