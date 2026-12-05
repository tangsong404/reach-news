import SwiftUI

/// The row of draft-image thumbnails above the composer capsule. Each
/// thumbnail carries its index id and a remove button.
struct AskAttachmentStrip: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale

    let attachments: [AskPendingAttachment]
    var onRemove: (AskPendingAttachment) -> Void

    @State private var thumbnails: [String: UIImage] = [:]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(attachments.enumerated()), id: \.element.id) { index, attachment in
                    ZStack(alignment: .topTrailing) {
                        thumbnail(for: attachment)
                        Button { onRemove(attachment) } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(Color.white)
                                .background(Color.black.opacity(0.35), in: Circle())
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .offset(x: 6, y: -6)
                        .accessibilityLabel(L10n.string("ask.attachment.remove", locale: locale))
                        .accessibilityIdentifier("ask-attachment-remove-\(index)")
                    }
                    .accessibilityIdentifier("ask-attachment-\(index)")
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityIdentifier("ask-attachment-strip")
        .task(id: attachments.map(\.id).joined(separator: ",")) {
            for attachment in attachments where thumbnails[attachment.id] == nil {
                if let image = await Task.detached(priority: .userInitiated, operation: {
                    UIImage(contentsOfFile: attachment.fileURL.path)
                }).value {
                    thumbnails[attachment.id] = image
                }
            }
        }
    }

    @ViewBuilder
    private func thumbnail(for attachment: AskPendingAttachment) -> some View {
        if let image = thumbnails[attachment.id] {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                .frame(width: 56, height: 56)
        }
    }
}
