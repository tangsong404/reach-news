import SwiftUI
import UIKit

/// Native multi-line input with a stable text-input accessibility identity.
struct AskComposerTextView: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let fontSize: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.textColor = UIColor(Palette.ink)
        view.font = .systemFont(ofSize: fontSize)
        view.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 4)
        view.accessibilityIdentifier = "ask-composer-field"
        view.isAccessibilityElement = true
        view.isScrollEnabled = false
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.text = $text
        if view.markedTextRange == nil && view.text != text { view.text = text }
        view.font = .systemFont(ofSize: fontSize)
        view.accessibilityLabel = placeholder
        view.invalidateIntrinsicContentSize()
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        let measured = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let maximum = fontSize * 6 + 20
        uiView.isScrollEnabled = measured.height > maximum
        return CGSize(width: width, height: max(44, min(maximum, measured.height)))
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func textViewDidChange(_ view: UITextView) {
            text.wrappedValue = view.text
            view.invalidateIntrinsicContentSize()
        }
    }
}
