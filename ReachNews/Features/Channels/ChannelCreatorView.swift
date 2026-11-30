import SwiftUI

/// Not AvatarView: this is another person's public photo, not the current account cache.
struct ChannelCreatorView: View {
    let creator: ChannelCreator
    @Environment(AppEnvironment.self) private var env
    @AppTypography private var typography

    var body: some View {
        HStack(spacing: 8) {
            AsyncImage(url: creator.avatarURL(origin: env.session.resolvedBaseURL)) { phase in
                if case let .success(image) = phase {
                    image.resizable().scaledToFill()
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .resizable().scaledToFit().foregroundStyle(Palette.inkTertiary)
                }
            }
            .frame(width: 24, height: 24).clipShape(Circle())
            .accessibilityHidden(true)
            Text(creator.name)
                .font(typography.body(13))
                .foregroundStyle(Palette.inkSecondary)
                .lineLimit(2)
                .accessibilityIdentifier("channel-creator-name-\(creator.id)")
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("channel-creator-\(creator.id)")
    }
}
