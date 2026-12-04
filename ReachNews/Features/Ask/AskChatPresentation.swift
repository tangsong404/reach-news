import Foundation

/// Assistant messages arrive as one thought per bubble; the boundary travels
/// with the content as structure from the server (a separator marker embedded
/// in the text, or a blocks array). The client never re-splits by paragraph:
/// a paragraph is not a thought, and paragraph chopping both merges distinct
/// thoughts and splits single ones.
///
/// Until the server sends structured blocks, a message without the marker is
/// a single block. See workspace/reachnews-ask-backend-todo.md item 1.
enum AskMessageBlocks {
    /// Separator marker the server embeds between thoughts.
    static let separator = "<message_break/>"

    static func parts(_ text: String) -> [String] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return text.components(separatedBy: separator)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

/// Only known public capabilities map to UI copy. No raw tool title/args/path is displayed.
enum AskActivityPresentation {
    static func key(for toolName: String?) -> String {
        switch toolName {
        case "get_brief": return "ask.chat.readingBrief"
        case "read_item": return "ask.chat.readingSource"
        case "read_file", "list_files": return "ask.chat.readingFiles"
        case "write_file", "present_file": return "ask.chat.preparingFile"
        case "list_channels": return "ask.chat.readingChannels"
        case "propose_action": return "ask.chat.preparingProposal"
        case "web_search": return "ask.private.searchUnavailable"
        default: return "ask.chat.working"
        }
    }
}
