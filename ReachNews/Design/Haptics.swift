import UIKit

/// Small shared haptic helper for the Ask interactions (copy, send, stop).
/// Notification feedback for completed actions, light impact for taps.
final class HapticManager {
    static let shared = HapticManager()
    private init() {}

    enum Kind {
        case success
        case warning
        case light
    }

    func play(_ kind: Kind) {
        switch kind {
        case .success:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .light:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}
