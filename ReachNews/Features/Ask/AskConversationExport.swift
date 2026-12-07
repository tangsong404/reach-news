import Foundation
import SwiftUI
import UIKit

struct AskExportMessage: Identifiable, Equatable {
    let id: String
    let seq: Int
    let role: String
    let text: String
    let createdAt: String
}
struct AskPublicChatRecord {
    let messages: [AskExportMessage]
    let approvals: [String]
    let references: [String]

    func markdown(title: String, userLabel: String, assistantLabel: String) throws -> String {
        var parts = ["# " + title.replacingOccurrences(of: "\n", with: " ")]
        for message in messages.sorted(by: { $0.seq < $1.seq }) {
            let role = message.role == "user" ? userLabel : assistantLabel
            parts.append("## " + role + " · " + message.createdAt + "\n\n" + message.text)
        }
        if !approvals.isEmpty { parts.append("## " + "Approvals" + "\n\n" + approvals.joined(separator: "\n\n")) }
        if !references.isEmpty { parts.append("## " + "References" + "\n\n" + references.map { "- " + Self.literalReference($0) }.joined(separator: "\n")) }
        let text = parts.joined(separator: "\n\n---\n\n") + "\n"
        guard text.utf8.count <= 32 * 1_024 * 1_024 else { throw AskChatReadError.tooLarge }
        return text
    }

    private static func literalReference(_ value: String) -> String {
        let text = value.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
        var fence = "`"
        while text.contains(fence) { fence += "`" }
        return fence + " " + text + " " + fence
    }
    private static func safeRelativePath(_ path: String) -> Bool {
        !path.hasPrefix("/") && !path.contains("\\") && !path.contains(":")
            && !path.components(separatedBy: "/").contains("..")
            && path.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
    }

    /// Deliberate allowlist: never recursively print arbitrary result dictionaries.
    static func resultText(_ result: AskValue?) -> String {
        guard let result else { return "" }
        var output: [String] = []
        for key in ["decision", "status", "reason", "code"] {
            if let value = result[key].string { output.append(key + ": " + value) }
        }
        for object in [result, result["result"]] {
            if let id = object["channelId"].string { output.append("channel: " + id) }
            if case .bool(let value) = object["subscribed"] { output.append("subscribed: " + String(value)) }
            if case .bool(let value) = object["enabled"] { output.append("enabled: " + String(value)) }
        }
        return output.joined(separator: "; ")
    }

    static func archive(_ detail: AskContextArchiveDetail) throws -> AskPublicChatRecord {
        guard detail.available, detail.status == "available", detail.readOnly, detail.version == 1 else { throw AskClientError.inaccessible }
        guard detail.files.allSatisfy({ safeRelativePath($0.path) }), detail.artifacts.allSatisfy({ safeRelativePath($0.path) }) else { throw AskClientError.protocolMismatch }
        let messages = detail.messages.filter { ["user", "assistant"].contains($0.role) }.map {
            AskExportMessage(id: $0.id, seq: $0.seq, role: $0.role, text: $0.text, createdAt: $0.createdAt)
        }
        let approvals = detail.auditReceipts.map { item in
            [item.summary ?? item.operation, "status: " + item.status, "action: " + item.actionStatus,
             item.decision.map { "decision: " + $0 } ?? "", resultText(item.result)].filter { !$0.isEmpty }.joined(separator: "\n")
        }
        let references = detail.origins.map { "snapshot: " + $0.snapshotId } + detail.artifacts.map { $0.name + " (" + $0.mime + ", " + String($0.bytes) + " bytes)" }
            + detail.files.map { $0.path + ($0.bytes.map { " (" + String($0) + " bytes)" } ?? "") }
        return AskPublicChatRecord(messages: messages, approvals: approvals, references: Array(Set(references)).sorted())
    }
}

enum AskChatReadError: Error, Equatable {
    case changed, pending, busy, tooLarge, incomplete
    var key: String {
        switch self {
        case .changed: return "agent.contextChanged"
        case .pending: return "ask.export.pending"
        case .busy: return "ask.export.busy"
        case .tooLarge: return "ask.export.tooLarge"
        case .incomplete: return "ask.export.incomplete"
        }
    }
}

/// Only GETs. No activate/refresh (which can reconcile or resend outbox work).
@MainActor
enum AskChatReader {
    static func read(api: AskAgentServing, agentID: String, userID: String, conversationID: String,
                     validate: () throws -> Void) async throws -> AskPublicChatRecord {
        var cursor = AskCursors()
        var messages: [String: AskExportMessage] = [:]
        var proposals: [String: (date: String, text: String)] = [:]
        var artifacts: [String: String] = [:]
        var sources = Set<String>()
        var bytes = 0
        for _ in 0..<512 {
            try Task.checkCancellation(); try validate()
            let page = try await api.context(conversationID: conversationID, cursors: cursor)
            try Task.checkCancellation(); try validate()
            guard page.protocolVersion == 3, page.capabilities?.persistentAgent == true,
                  page.capabilities?.contextSnapshots == true, page.capabilities?.messageSegments == true,
                  page.conversation.id == conversationID, page.conversation.userId == userID,
                  page.conversation.kind == "agent", page.state?.agentId == agentID,
                  page.state?.conversationId == conversationID, page.state?.phase != "restricted", page.state?.lastError != "access_revoked" else { throw AskChatReadError.changed }
            guard page.messages.allSatisfy({ $0.conversationId == conversationID }),
                  page.executions.allSatisfy({ $0.conversationId == conversationID }),
                  page.proposals.allSatisfy({ $0.conversationId == conversationID }),
                  page.artifacts.allSatisfy({ $0.conversationId == conversationID }) else { throw AskClientError.protocolMismatch }
            for item in page.messages where ["user", "assistant"].contains(item.role) {
                let visible = AskExportMessage(id: item.id, seq: item.seq, role: item.role, text: item.text, createdAt: item.createdAt)
                if let old = messages[item.id], old != visible { throw AskChatReadError.incomplete }
                if messages[item.id] == nil { bytes += item.text.utf8.count }
                messages[item.id] = visible
            }
            for item in page.executions { if let source = item.sourceBriefId { sources.insert(source) } }
            for item in page.proposals {
                let text = ([item.summary ?? item.operation, "status: " + item.status, "action: " + (item.actionStatus ?? "not_started")]
                    + (item.effects ?? []) + (item.warnings ?? []).map(\.message)
                    + [AskPublicChatRecord.resultText(item.result)]).filter { !$0.isEmpty }.joined(separator: "\n")
                if proposals[item.id] == nil { bytes += text.utf8.count }
                proposals[item.id] = (item.createdAt, text)
            }
            for item in page.artifacts {
                let text = item.name + " (" + item.mime + ", " + String(item.bytes) + " bytes)"
                if artifacts[item.id] == nil { bytes += text.utf8.count }
                artifacts[item.id] = text
            }
            guard bytes <= 32 * 1_024 * 1_024 else { throw AskChatReadError.tooLarge }
            let next = page.cursors
            let pairs: [(Bool, Int, Int)] = [(page.hasMore.messages, cursor.messageAfter, next.messageAfter),
                (page.hasMore.events, cursor.after, next.after), (page.hasMore.executions, cursor.executionAfter, next.executionAfter),
                (page.hasMore.activities, cursor.activityAfter, next.activityAfter), (page.hasMore.proposals, cursor.proposalAfter, next.proposalAfter),
                (page.hasMore.artifacts, cursor.artifactAfter, next.artifactAfter)]
            guard pairs.allSatisfy({ $0.2 >= $0.1 && (!$0.0 || $0.2 > $0.1) }) else { throw AskChatReadError.incomplete }
            if !page.hasMore.any {
                let all = messages.values.sorted { $0.seq < $1.seq }
                guard Set(all.map(\.seq)).count == all.count else { throw AskChatReadError.incomplete }
                let approvals = proposals.values.sorted { $0.date < $1.date }.map { $0.text }
                let refs = sources.map { "brief: " + $0 } + Array(artifacts.values)
                return AskPublicChatRecord(messages: all, approvals: approvals, references: Array(Set(refs)).sorted())
            }
            cursor = next
        }
        throw AskChatReadError.incomplete
    }
}

final class AskMarkdownFile: Identifiable {
    let id: UUID
    let url: URL
    private let directory: URL
    private static var root: URL { FileManager.default.temporaryDirectory.appendingPathComponent("ReachNewsChatExports", isDirectory: true) }
    init(text: String) throws {
        let identifier = UUID()
        let folderURL = Self.root.appendingPathComponent(identifier.uuidString, isDirectory: true)
        id = identifier
        directory = folderURL
        url = folderURL.appendingPathComponent("ReachNews-chat.md")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var folder = directory; var values = URLResourceValues(); values.isExcludedFromBackup = true; try folder.setResourceValues(values)
        try Data(text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
    }
    func remove() {
        let folder = directory.resolvingSymlinksInPath().standardizedFileURL
        guard folder.deletingLastPathComponent() == Self.root.resolvingSymlinksInPath().standardizedFileURL,
              folder.lastPathComponent == id.uuidString else { return }
        try? FileManager.default.removeItem(at: folder)
    }
    deinit { remove() }
}

struct AskMarkdownShareView: UIViewControllerRepresentable {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.colorScheme) private var colorScheme
    let file: AskMarkdownFile
    var onFinish: () -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let view = UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
        view.view.accessibilityIdentifier = "ask-markdown-share"
        applyAppearance(view)
        view.completionWithItemsHandler = { _, _, _, _ in Task { @MainActor in onFinish() } }
        return view
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) { applyAppearance(uiViewController) }
    private func applyAppearance(_ controller: UIActivityViewController) {
        controller.view.tintColor = UIColor(env.appearance.accent)
        controller.overrideUserInterfaceStyle = colorScheme == .dark ? .dark : .light
        // Do not replace the system share material or remote activity surfaces.
    }
}
