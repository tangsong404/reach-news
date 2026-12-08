import SwiftUI
import UIKit

struct AskMessageSelection: Identifiable {
    let id = UUID()
    let quote: AskMessageQuote
}

struct AskMessageSelectionView: View {
    let selection: AskMessageSelection
    var onReply: (AskMessageQuote) -> Void
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var selectedText = ""

    var body: some View {
        NavigationStack {
            SelectableMessageText(text: selection.quote.text, selectedText: $selectedText,
                                  ink: UIColor(Palette.ink), accent: UIColor(env.appearance.accent))
                .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
                .tint(env.appearance.accent)
                .navigationTitle(L10n.string("ask.action.selectText", locale: locale))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(L10n.string("common.done", locale: locale)) { dismiss() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(L10n.string("ask.action.reply", locale: locale)) {
                            let original = selection.quote
                            onReply(AskMessageQuote(conversationID: original.conversationID, messageID: original.messageID,
                                                    title: original.title, text: selectedText))
                            dismiss()
                        }.disabled(selectedText.isEmpty)
                        .accessibilityIdentifier("ask-selection-reply")
                    }
                }
        }
    }
}

struct SelectableMessageText: UIViewRepresentable {
    let text: String
    @Binding var selectedText: String
    var ink: UIColor
    var accent: UIColor
    func makeCoordinator() -> Coordinator { Coordinator(selectedText: $selectedText) }
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.adjustsFontForContentSizeCategory = true
        view.font = .preferredFont(forTextStyle: .body)
        Self.apply(to: view, text: text, ink: ink, accent: accent)
        view.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        view.accessibilityIdentifier = "ask-selectable-message"
        view.delegate = context.coordinator
        return view
    }
    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.selectedText = $selectedText
        Self.apply(to: view, text: text, ink: ink, accent: accent)
    }
    /// Reapplying an appearance must not replace unchanged text or its selection.
    static func apply(to view: UITextView, text: String, ink: UIColor, accent: UIColor) {
        if view.text != text { view.text = text }
        view.backgroundColor = .clear
        view.textColor = ink
        view.tintColor = accent
    }
    final class Coordinator: NSObject, UITextViewDelegate {
        var selectedText: Binding<String>
        init(selectedText: Binding<String>) { self.selectedText = selectedText }
        func textViewDidChangeSelection(_ textView: UITextView) {
            let text = textView.text ?? ""
            let value = Range(textView.selectedRange, in: text).map { String(text[$0]) } ?? ""
            if selectedText.wrappedValue != value { selectedText.wrappedValue = value }
        }
    }
}
