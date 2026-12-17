import Foundation

/// Local composition metadata, never an additional HTTP field or authorization.
struct AskMessageQuote: Identifiable, Equatable {
    let id = UUID()
    let conversationID: String
    let messageID: String
    let title: String
    let text: String

    func body(reply: String) -> String {
        let quoted = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n").map { "> " + $0 }.joined(separator: "\n")
        return title + "\n" + quoted + "\n\n" + reply
    }
}
