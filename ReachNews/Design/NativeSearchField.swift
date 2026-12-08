import SwiftUI
import UIKit

/// System search-field chrome, shared by feed search and the brief question input.
/// The question field uses a Send return key without pretending to run a search.
struct NativeSearchField: UIViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let identifier: String
    var sendsQuestion = false
    var focusRequest: UUID? = nil
    var onSubmit: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISearchBar {
        let bar = UISearchBar()
        bar.searchBarStyle = .minimal
        bar.backgroundImage = UIImage()
        bar.delegate = context.coordinator
        bar.searchTextField.accessibilityIdentifier = identifier
        bar.searchTextField.autocorrectionType = .no
        bar.searchTextField.autocapitalizationType = .none
        return bar
    }

    func updateUIView(_ bar: UISearchBar, context: Context) {
        context.coordinator.parent = self
        if bar.text != text { bar.text = text }
        bar.placeholder = placeholder
        bar.returnKeyType = sendsQuestion ? .send : .search
        bar.enablesReturnKeyAutomatically = sendsQuestion
        if let request = focusRequest, context.coordinator.lastFocus != request {
            let coordinator = context.coordinator
            DispatchQueue.main.async { [weak bar] in
                guard let bar, bar.window != nil, coordinator.parent.focusRequest == request else { return }
                if bar.becomeFirstResponder() { coordinator.lastFocus = request }
            }
        }
        if sendsQuestion {
            bar.setImage(UIImage(systemName: "bubble.left"), for: .search, state: .normal)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISearchBar, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        return CGSize(width: width, height: Self.fittingHeight(for: uiView, width: width))
    }

    /// Preserve native chrome and font sizing; allocate its real height instead
    /// of forcing an accessibility-sized search field into a 56pt container.
    static func fittingHeight(for bar: UISearchBar, width: CGFloat) -> CGFloat {
        let field = bar.searchTextField
        let fieldWidth = max(1, width - 16)
        let measured = field.sizeThatFits(CGSize(width: fieldWidth, height: .greatestFiniteMagnitude)).height
        let compressed = field.systemLayoutSizeFitting(
            CGSize(width: fieldWidth, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        let contentHeight = max(measured, compressed, field.intrinsicContentSize.height, (field.font?.lineHeight ?? 0) + 12)
        return max(56, bar.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height, ceil(contentHeight + 16))
    }

    final class Coordinator: NSObject, UISearchBarDelegate {
        var parent: NativeSearchField
        var lastFocus: UUID?
        init(_ parent: NativeSearchField) { self.parent = parent }
        func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
            parent.text = searchText
        }
        func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
            searchBar.resignFirstResponder()
            parent.onSubmit()
        }
    }
}
