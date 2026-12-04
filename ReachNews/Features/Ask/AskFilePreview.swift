import SwiftUI

struct AskFilePreview: View {
    @Bindable var store: AskConversationStore
    @Environment(\.appLocale) private var locale
    @State private var shareURL: URL?
    @AppTypography private var typography
    var body: some View {
        NavigationStack {
            ScrollView {
                Text(store.fileText ?? "").font(typography.body(15)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            .navigationTitle(store.fileArtifact?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.string("common.done", locale: locale)) { store.closeFile() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { shareURL = try? store.fileForExport() } label: { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel(L10n.string("ask.private.export", locale: locale))
                }
            }
            .sheet(isPresented: Binding(get: { shareURL != nil && !store.inaccessible }, set: { if !$0 { shareURL = nil } })) {
                if let shareURL { AskFileShare(url: shareURL) }
            }
            .onChange(of: store.inaccessible) { _, revoked in if revoked { shareURL = nil } }
            .accessibilityElement(children: .contain).accessibilityIdentifier("ask-file-preview")
        }
    }
}
private struct AskFileShare: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
