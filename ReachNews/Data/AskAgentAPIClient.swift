import Foundation
import CryptoKit

/// The persistent, owner-scoped v3 API. It never falls back to the per-brief API.
protocol AskAgentServing: AnyObject {
    var identity: String? { get }
    func bootstrap() async throws -> AskAgentBootstrap
    func context(conversationID: String, cursors: AskCursors) async throws -> AskSnapshot
    func enqueue(text: String, requestID: String, sourceBriefID: String?) async throws -> AskAgentMessageReceipt
    func agent() async throws -> AskAgent
    func updatePrompt(prompt: String, expectedVersion: Int) async throws -> AskAgent
    func state() async throws -> AskAgentState
    func statusEvents(after: Int) async throws -> AskAgentEventPage
    func statusEventRequest(after: Int) throws -> URLRequest
    func archives(after: String?) async throws -> AskContextArchiveList
    func archiveDetail(id: String) async throws -> AskContextArchiveDetail
    func save(name: String, requestID: String, expectedConversationID: String) async throws -> AskSaveReceipt
    func clear(requestID: String, expectedConversationID: String) async throws -> AskClearReceipt
    func archive(name: String, requestID: String, expectedConversationID: String) async throws -> AskSaveReceipt
    func restore(snapshotID: String, requestID: String, expectedConversationID: String) async throws -> AskRestoreReceipt
}

final class AskAgentAPIClient: AskAgentServing {
    let baseURL: URL
    private let credentials: CredentialProviding
    private let transport: HTTPTransporting
    private static let maximumSafeInteger = 9_007_199_254_740_991

    init(baseURL: URL, credentials: CredentialProviding, transport: HTTPTransporting = AskHTTPTransport()) {
        self.baseURL = baseURL
        self.credentials = credentials
        self.transport = transport
    }

    var identity: String? {
        guard let token = credentials.token(), !token.isEmpty else { return nil }
        let binding = baseURL.absoluteString + "\u{0}" + token
        return SHA256.hash(data: Data(binding.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func bootstrap() async throws -> AskAgentBootstrap {
        try await json(makeRequest(path: "/api/v1/ask", query: [URLQueryItem(name: "limit", value: "100")]),
                       status: 200, kind: "bootstrap")
    }

    func context(conversationID: String, cursors: AskCursors = AskCursors()) async throws -> AskSnapshot {
        try requireCursor(cursors.after)
        try requireCursor(cursors.messageAfter)
        try requireCursor(cursors.executionAfter)
        try requireCursor(cursors.activityAfter)
        try requireCursor(cursors.proposalAfter)
        try requireCursor(cursors.artifactAfter)
        return try await json(makeRequest(path: "/api/v1/ask/conversations/\(component(conversationID))", query: cursors.query),
                              status: 200, kind: "contextSnapshot")
    }

    func enqueue(text: String, requestID: String, sourceBriefID: String? = nil) async throws -> AskAgentMessageReceipt {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.utf16.count <= 20_000 else { throw AskClientError.invalidInput }
        try requireKey(requestID)
        if let sourceBriefID { try requireOpaqueID(sourceBriefID) }
        let body: [String: Any] = ["message": text, "requestId": requestID,
                                   "sourceBriefId": sourceBriefID.map { $0 as Any } ?? NSNull()]
        var request = try makeRequest(path: "/api/v1/ask/messages", method: "POST", body: body)
        request.setValue(requestID, forHTTPHeaderField: "Idempotency-Key")
        return try await json(request, status: 202, kind: "messageReceipt")
    }

    func agent() async throws -> AskAgent {
        try await json(makeRequest(path: "/api/v1/ask/agent"), status: 200, kind: "agent")
    }

    func updatePrompt(prompt: String, expectedVersion: Int) async throws -> AskAgent {
        guard prompt.utf16.count <= 20_000, expectedVersion > 0,
              expectedVersion <= Self.maximumSafeInteger else { throw AskClientError.invalidInput }
        return try await json(makeRequest(path: "/api/v1/ask/agent", method: "PATCH",
                                          body: ["prompt": prompt, "expectedVersion": expectedVersion]),
                              status: 200, kind: "agent")
    }

    func state() async throws -> AskAgentState {
        try await json(makeRequest(path: "/api/v1/ask/state"), status: 200, kind: "state")
    }

    func statusEvents(after: Int) async throws -> AskAgentEventPage {
        try requireCursor(after)
        return try await json(makeRequest(path: "/api/v1/ask/events", query: [
            URLQueryItem(name: "after", value: String(after)), URLQueryItem(name: "limit", value: "100")
        ]), status: 200, kind: "eventPage")
    }

    /// This cursor belongs only to ask_agent_events, never conversation events or message seq.
    func statusEventRequest(after: Int) throws -> URLRequest {
        try requireCursor(after)
        var request = try makeRequest(path: "/api/v1/ask/events", query: [URLQueryItem(name: "after", value: String(after))])
        request.timeoutInterval = 40
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(String(after), forHTTPHeaderField: "Last-Event-ID")
        return request
    }

    func archives(after: String? = nil) async throws -> AskContextArchiveList {
        var query = [URLQueryItem(name: "limit", value: "50")]
        if let after {
            // Snapshot cursors are opaque strings, including the empty starting cursor.
            guard hasNoControls(after) else { throw AskClientError.invalidInput }
            query.append(URLQueryItem(name: "after", value: after))
        }
        return try await json(makeRequest(path: "/api/v1/ask/snapshots", query: query), status: 200, kind: "archives")
    }

    func archiveDetail(id: String) async throws -> AskContextArchiveDetail {
        try await json(makeRequest(path: "/api/v1/ask/snapshots/\(component(id))"), status: 200, kind: "archiveDetail")
    }

    func save(name: String, requestID: String, expectedConversationID: String) async throws -> AskSaveReceipt {
        let request = try contextRequest(path: "/api/v1/ask/snapshots", name: name,
                                         requestID: requestID, expectedConversationID: expectedConversationID)
        return try await json(request, status: 201, kind: "save")
    }

    func clear(requestID: String, expectedConversationID: String) async throws -> AskClearReceipt {
        let request = try contextRequest(path: "/api/v1/ask/clear", requestID: requestID,
                                         expectedConversationID: expectedConversationID)
        return try await json(request, status: 200, kind: "clear")
    }

    func archive(name: String, requestID: String, expectedConversationID: String) async throws -> AskSaveReceipt {
        let request = try contextRequest(path: "/api/v1/ask/archive", name: name,
                                         requestID: requestID, expectedConversationID: expectedConversationID)
        return try await json(request, status: 201, kind: "save")
    }

    func restore(snapshotID: String, requestID: String, expectedConversationID: String) async throws -> AskRestoreReceipt {
        let request = try contextRequest(path: "/api/v1/ask/snapshots/\(component(snapshotID))/restore",
                                         requestID: requestID, expectedConversationID: expectedConversationID)
        return try await json(request, status: 200, kind: "restore")
    }

    private func contextRequest(path: String, name: String? = nil, requestID: String,
                                expectedConversationID: String) throws -> URLRequest {
        try requireKey(requestID)
        try requireOpaqueID(expectedConversationID)
        var body: [String: Any] = ["requestId": requestID, "expectedConversationId": expectedConversationID]
        if let name {
            guard name.utf16.count <= 240, hasNoControls(name),
                  name.unicodeScalars.allSatisfy({ $0.properties.generalCategory != .format }) else {
                throw AskClientError.invalidInput
            }
            body["name"] = name
        }
        var request = try makeRequest(path: path, method: "POST", body: body)
        request.setValue(requestID, forHTTPHeaderField: "Idempotency-Key")
        return request
    }

    private func hasNoControls(_ value: String) -> Bool {
        value.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) }
    }
    private func requireOpaqueID(_ value: String) throws {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              hasNoControls(value) else { throw AskClientError.invalidInput }
    }
    private func requireKey(_ value: String) throws {
        try requireOpaqueID(value)
        guard value.utf16.count <= 128 else { throw AskClientError.invalidInput }
    }
    private func requireCursor(_ value: Int) throws {
        guard value >= 0, value <= Self.maximumSafeInteger else { throw AskClientError.invalidInput }
    }
    private func component(_ value: String) throws -> String {
        try requireOpaqueID(value)
        guard value != ".", value != "..",
              let encoded = value.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_"))) else {
            throw AskClientError.invalidInput
        }
        return encoded
    }

    private func makeRequest(path: String, method: String = "GET", body: [String: Any]? = nil,
                             query: [URLQueryItem] = []) throws -> URLRequest {
        guard let token = credentials.token(), !token.isEmpty, hasNoControls(token) else { throw AskClientError.unauthorized }
        guard var parts = URLComponents(url: baseURL, resolvingAgainstBaseURL: false),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""),
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil else {
            throw AskClientError.unavailable
        }
        parts.percentEncodedPath = path
        parts.queryItems = query.isEmpty ? nil : query
        parts.fragment = nil
        guard let url = parts.url else { throw AskClientError.unavailable }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method
        request.httpShouldHandleCookies = false
        request.timeoutInterval = 25
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        if let body {
            let data = try JSONSerialization.data(withJSONObject: body)
            guard data.count <= 100_000 else { throw AskClientError.tooLarge }
            request.httpBody = data
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func json<T: Decodable>(_ request: URLRequest, status: Int, kind: String) async throws -> T {
        let data: Data
        let response: HTTPURLResponse
        do { (data, response) = try await transport.send(request) }
        catch {
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw AskClientError.transport
        }
        guard response.statusCode == status else {
            if (200..<300).contains(response.statusCode) { throw AskClientError.protocolMismatch }
            if response.statusCode == 401 { throw AskClientError.unauthorized }
            if response.statusCode == 404 { throw AskClientError.inaccessible }
            let envelope = try? JSONDecoder().decode(AskValue.self, from: data)
            throw AskClientError.server(envelope?["error"]["code"].string ?? "request_failed")
        }
        do {
            try AskV3Wire.validate(data, kind: kind)
            return try JSONDecoder().decode(T.self, from: data)
        } catch { throw AskClientError.protocolMismatch }
    }
}
