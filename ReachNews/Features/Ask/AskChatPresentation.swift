import Foundation

/// Presentation-only slices; the durable message ID, text and sequence never change.
enum AskBubbleSplitter {
    static func parts(_ text: String) -> [String] {
        let lines = text.components(separatedBy: "\n")
        var blocks: [String] = []
        var current: [String] = []
        var fence: Character?
        var fenceLength = 0
        func flush() {
            let block = current.joined(separator: "\n").trimmingCharacters(in: .newlines)
            if !block.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { blocks.append(block) }
            current = []
        }
        for (lineIndex, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let first = trimmed.first, first == "`" || first == "~" {
                let count = trimmed.prefix(while: { $0 == first }).count
                if count >= 3 {
                    if fence == nil { flush(); fence = first; fenceLength = count }
                    else if fence == first && count >= fenceLength && trimmed.dropFirst(count).allSatisfy({ $0.isWhitespace }) {
                        current.append(line); fence = nil; flush(); continue
                    }
                }
            }
            if fence == nil && trimmed.isEmpty {
                let structured = current.contains { source in
                    let value = source.trimmingCharacters(in: .whitespaces)
                    return value.hasPrefix("- ") || value.hasPrefix("* ") || value.hasPrefix("+ ")
                        || value.hasPrefix(">") || value.hasPrefix("|")
                        || value.range(of: "^[0-9]+[.)] ", options: .regularExpression) != nil
                        || source.hasPrefix("    ")
                }
                if structured && lineIndex + 1 < lines.count { current.append(line) }
                else { flush() }
            } else { current.append(line) }
        }
        flush()
        // A separated link definition could break a reference in another bubble. Preserve that document.
        if lines.contains(where: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("[") && $0.contains("]:") }) {
            return text.isEmpty ? [] : [text]
        }
        return blocks.flatMap(splitLongParagraph)
    }

    private static func splitLongParagraph(_ block: String) -> [String] {
        guard block.count > 420, !block.contains("\n"),
              block.range(of: "^[0-9]+[.)] ", options: .regularExpression) == nil,
              !["```", "~~~", "#", ">", "- ", "* ", "+ ", "|", "    "].contains(where: { block.hasPrefix($0) }),
              !block.contains("[") && !block.contains("`") && !block.contains("*") && !block.contains("_") else { return [block] }
        var parts: [String] = []
        var current = ""
        for character in block {
            current.append(character)
            if current.count >= 240 && "。！？.!?".contains(character) {
                parts.append(current); current = ""
            }
        }
        if !current.isEmpty { parts.append(current) }
        return parts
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
