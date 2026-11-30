import Foundation

/// Categories are navigation within the channel screen, not disclosure sections.
enum ChannelCategory: String, CaseIterable, Identifiable {
    case mine
    case subscribed
    case discover

    var id: String { rawValue }
    var labelKey: String { "channel.category." + rawValue }
}
