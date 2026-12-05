import Foundation

/// Public presentation only; never used to infer ownership or write permission.
struct ChannelCreator: Equatable, Hashable, Identifiable {
    let id: String
    let name: String
    let avatarURLPath: String?

    func avatarURL(origin: URL) -> URL? {
        guard let avatarURLPath, var base = URLComponents(url: origin, resolvingAgainstBaseURL: false) else { return nil }
        base.path = "/"; base.query = nil; base.fragment = nil
        guard let root = base.url, let url = URL(string: avatarURLPath, relativeTo: root)?.absoluteURL,
              url.scheme == root.scheme, url.host == root.host, url.port == root.port,
              url.user == nil, url.password == nil else { return nil }
        return url
    }
}
