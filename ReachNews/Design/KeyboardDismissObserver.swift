import SwiftUI
import UIKit

/// Reports UIKit's actual window coordinates, including hosted-view offsets.
/// A noninteractive background probe never becomes a second touch target.
struct KeyboardDismissExclusionFrame: UIViewRepresentable {
    @Binding var frame: CGRect
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) {
        view.report = { frame = $0 }
        view.setNeedsLayout()
    }
    final class Probe: UIView {
        var report: ((CGRect) -> Void)?
        private var lastFrame: CGRect?
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { nil }
        override func didMoveToWindow() { super.didMoveToWindow(); setNeedsLayout() }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard let window else { return }
            let value = convert(bounds, to: window)
            guard value != lastFrame else { return }
            lastFrame = value
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window != nil, self.lastFrame == value else { return }
                self.report?(value)
            }
        }
    }
}

/// Observes blank taps without installing a competing SwiftUI gesture on rows.
/// Never handles a control, text input, or navigable table/collection row.
struct KeyboardDismissObserver: UIViewRepresentable {
    /// SwiftUI controls are not necessarily UIControls. Their window frames are
    /// excluded explicitly so a window observer cannot compete with navigation.
    var excludedFrames: [CGRect] = []
    func makeUIView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.excludedFrames = excludedFrames
        return view
    }
    func updateUIView(_ uiView: ObserverView, context: Context) { uiView.excludedFrames = excludedFrames }

    final class ObserverView: UIView, UIGestureRecognizerDelegate {
        var excludedFrames: [CGRect] = []
        func excludes(_ pointInWindow: CGPoint) -> Bool { excludedFrames.contains { $0.contains(pointInWindow) } }
        private weak var observedWindow: UIWindow?
        private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if observedWindow !== window {
                observedWindow?.removeGestureRecognizer(tap)
                observedWindow = window
                tap.cancelsTouchesInView = false
                tap.delaysTouchesBegan = false
                tap.delaysTouchesEnded = false
                tap.delegate = self
                window?.addGestureRecognizer(tap)
            }
        }

        @objc private func dismissKeyboard() { window?.endEditing(true) }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let window, !isHidden else { return false }
            // Only observe this screen's bounds, not unrelated modal/tab contents.
            let point = touch.location(in: self)
            guard bounds.contains(point), self.window === window,
                  !excludes(touch.location(in: window)) else { return false }
            var node = touch.view
            while let view = node {
                if view is UIControl || view is UITextView || view is UITableViewCell || view is UICollectionViewCell {
                    return false
                }
                node = view.superview
            }
            return true
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
    }
}
