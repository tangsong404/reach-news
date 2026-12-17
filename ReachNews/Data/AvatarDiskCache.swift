import Foundation
import CryptoKit

/// Account and server scoped image cache. Credentials are only hashed, never persisted.
final class AvatarDiskCache {
    struct Entry: Codable {
        let userID: String
        let data: Data
        let resource: String
    }
    static let shared = AvatarDiskCache()
    private let root: URL
    private let lock = NSLock()

    init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AccountAvatars", isDirectory: true)
    }

    private func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private func originKey(_ origin: URL) -> String {
        var c = URLComponents(url: origin, resolvingAgainstBaseURL: false)!
        c.path = ""; c.query = nil; c.fragment = nil
        return c.string ?? origin.absoluteString
    }
    private func imageURL(userID: String, origin: URL) -> URL {
        root.appendingPathComponent("image-" + digest(originKey(origin) + "|" + userID) + ".json")
    }
    private func bindingURL(token: String, origin: URL) -> URL {
        root.appendingPathComponent("session-" + digest(originKey(origin) + "|" + token) + ".json")
    }

    func restore(token: String, origin: URL) -> Entry? {
        lock.lock(); defer { lock.unlock() }
        guard let data = try? Data(contentsOf: bindingURL(token: token, origin: origin)),
              let id = try? JSONDecoder().decode(String.self, from: data) else { return nil }
        return read(userID: id, origin: origin)
    }
    private func read(userID: String, origin: URL) -> Entry? {
        guard let bytes = try? Data(contentsOf: imageURL(userID: userID, origin: origin)),
              let entry = try? JSONDecoder().decode(Entry.self, from: bytes), entry.userID == userID else { return nil }
        return entry
    }
    func load(userID: String, origin: URL) -> Entry? {
        lock.lock(); defer { lock.unlock() }
        return read(userID: userID, origin: origin)
    }
    func store(data: Data, userID: String, resource: String, token: String, origin: URL) {
        guard !data.isEmpty, data.count < AvatarImageProcessor.maximumBytes else { return }
        lock.lock(); defer { lock.unlock() }
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let entry = Entry(userID: userID, data: data, resource: resource)
            try JSONEncoder().encode(entry).write(to: imageURL(userID: userID, origin: origin), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            try JSONEncoder().encode(userID).write(to: bindingURL(token: token, origin: origin), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch { /* A cache write must never turn a successful upload into an error. */ }
    }
    func purge(userID: String?, token: String?, origin: URL) {
        lock.lock(); defer { lock.unlock() }
        if let userID { try? FileManager.default.removeItem(at: imageURL(userID: userID, origin: origin)) }
        if let token { try? FileManager.default.removeItem(at: bindingURL(token: token, origin: origin)) }
    }
}
