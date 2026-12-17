import SwiftUI

struct AskFilePreview: View {
    @Bindable var store: AskConversationStore
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @State private var shareURL: URL?
    @AppTypography private var typography
    var body: some View {
        NavigationStack {
            ScrollView {
                Text(store.fileText ?? "").font(typography.body(15)).foregroundStyle(Palette.ink).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
            .tint(env.appearance.accent)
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
    @Environment(AppEnvironment.self) private var env
    @Environment(\.colorScheme) private var colorScheme
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        applyAppearance(controller)
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { applyAppearance(controller) }
    private func applyAppearance(_ controller: UIActivityViewController) {
        controller.view.tintColor = UIColor(env.appearance.accent)
        controller.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
    }
}
