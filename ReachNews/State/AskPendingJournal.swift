import Foundation
import CryptoKit

/// A protected, identity-bound outbox, not a cache of shared or assistant conversation history.
final class AskPendingJournal {
    struct Entry: Codable {
        var pending: [AskPendingMessage] = []
        var initialText: String?
        var initialID: String?
        var decisions: [AskPendingDecision]? = nil
        var receiptHandles: [AskPendingDecision]? = nil
        var initialSourceBriefId: String? = nil
        var initialConversationId: String? = nil
    }
    private let directory: URL
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AskOutbox", isDirectory: true)
    }
    private func url(identity: String, briefID: String) -> URL {
        let key = SHA256.hash(data: Data((identity + "\u{0}" + briefID).utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(key + ".json")
    }
    func load(identity: String, briefID: String) -> Entry {
        let path = url(identity: identity, briefID: briefID)
        guard let size = try? path.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 1_000_000,
              let data = try? Data(contentsOf: path), let entry = try? JSONDecoder().decode(Entry.self, from: data) else { return Entry() }
        return entry
    }
    func save(_ entry: Entry, identity: String, briefID: String) throws {
        let path = url(identity: identity, briefID: briefID)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                               attributes: [.posixPermissions: 0o700])
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        var folder = directory; try? folder.setResourceValues(values)
        let data = try JSONEncoder().encode(entry)
        guard data.count <= 1_000_000 else { throw AskClientError.tooLarge }
        try data.write(to: path, options: [.atomic, .completeFileProtection])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
    }
    func remove(identity: String, briefID: String) {
        let target = url(identity: identity, briefID: briefID)
        // Fixed hashed basename inside this journal's exact private directory, not an authored path.
        guard target.deletingLastPathComponent().standardizedFileURL == directory.standardizedFileURL else { return }
        try? FileManager.default.removeItem(at: target)
    }
}
