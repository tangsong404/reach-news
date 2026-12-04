import SwiftUI
import UIKit

/// Cached image is shown immediately; the same URL is conditionally revalidated in background.
struct AvatarView: View {
    let url: URL?
    var size: CGFloat = 46
    var previewData: Data? = nil
    @Environment(AppEnvironment.self) private var env
    @State private var remoteData: Data?

    var body: some View {
        ZStack {
            Circle().fill(Palette.paper)
            if let data = previewData ?? remoteData, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.fill")
                    .font(.system(size: size * 0.42, weight: .regular))
                    .foregroundStyle(Palette.inkTertiary)
            }
        }
        .frame(width: size, height: size)
        .overlay { Circle().strokeBorder(Palette.line, lineWidth: 1) }
        .clipShape(Circle())
        .accessibilityHidden(true)
        .task(id: url) {
            remoteData = nil
            guard let url, let userID = env.session.profile?.id else { return }
            let revision = env.session.avatarRevision
            do {
                // URLCache can use validators, while account disk data remains visible.
                var request = URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData)
                request.timeoutInterval = 15
                let (bytes, response) = try await URLSession.shared.data(for: request)
                guard !Task.isCancelled, env.session.profile?.id == userID,
                      env.session.avatarRevision == revision,
                      let http = response as? HTTPURLResponse, http.statusCode == 200,
                      bytes.count < AvatarImageProcessor.maximumBytes,
                      UIImage(data: bytes) != nil else { return }
                remoteData = bytes
                env.session.cacheLoadedAvatar(bytes, resource: url, userID: userID)
            } catch { /* Keep the cached image rather than flashing an empty avatar. */ }
        }
    }
}
