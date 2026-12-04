import Foundation
import CryptoKit

protocol AskServing: AnyObject {
    var identity: String? { get }
    func snapshot(briefID: String, conversationID: String?, cursors: AskCursors) async throws -> AskSnapshot
    func enqueue(briefID: String, text: String, requestID: String, attachmentIds: [String]) async throws -> AskAcceptedMessage
    /// Uploads one processed image and returns its server attachment id.
    /// The endpoint does not exist on the server yet (backend item 3); until
    /// it does, this is only reachable in the DEBUG fixture, where the plus
    /// button is gated on `capabilities.attachments`.
    func enqueueSourced(briefID: String, text: String, requestID: String, attachmentIds: [String], sourceBriefID: String?) async throws -> AskAcceptedMessage
    func uploadAttachment(fileURL: URL, mimeType: String) async throws -> String
    func cancel(conversationID: String, executionID: String) async throws -> AskExecution
    func decide(conversationID: String, proposalID: String, decision: String, requestID: String, expectedVersion: Int) async throws -> AskDecisionReceipt
    func receipt(conversationID: String, proposalID: String) async throws -> AskMinimalReceipt
    func download(conversationID: String, artifact: AskArtifact) async throws -> Data
    func eventRequest(conversationID: String, after: Int) throws -> URLRequest
}

extension AskServing {
    func enqueueSourced(briefID: String, text: String, requestID: String, attachmentIds: [String], sourceBriefID: String?) async throws -> AskAcceptedMessage {
        try await enqueue(briefID: briefID, text: text, requestID: requestID, attachmentIds: attachmentIds)
    }
    /// Enqueues a text-only message (no attachments). Default arguments are
    /// not permitted on protocol requirements, so the convenience lives here.
    func enqueue(briefID: String, text: String, requestID: String) async throws -> AskAcceptedMessage {
        try await enqueue(briefID: briefID, text: text, requestID: requestID, attachmentIds: [])
    }
}

/// Ask has a distinct asynchronous protocol. Old GET items / POST answer are never accepted here.
final class AskAPIClient: AskServing {
    let baseURL: URL
    private let credentials: CredentialProviding
    private let transport: HTTPTransporting
    private let protocolLock = NSLock()
    private var v2Identity: String?
    private var knowsV2: Bool {
        protocolLock.lock(); defer { protocolLock.unlock() }
        return v2Identity != nil && v2Identity == identity
    }
    private func setProtocolV2(_ enabled: Bool, for requestIdentity: String?) {
        protocolLock.lock(); defer { protocolLock.unlock() }
        guard identity == requestIdentity else { return }
        v2Identity = enabled ? requestIdentity : nil
    }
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
    func snapshot(briefID: String, conversationID: String?, cursors: AskCursors = AskCursors()) async throws -> AskSnapshot {
        let path = conversationID.map { "/api/v1/ask/conversations/\(component($0))" }
            ?? "/api/v1/briefs/\(component(briefID))/ask"
        let requestIdentity = identity
        let request = try makeRequest(path: path, query: cursors.query)
        let snapshot: AskSnapshot = try await json(request, status: 200)
        setProtocolV2(snapshot.supportsApprovalV2, for: requestIdentity)
        return snapshot
    }
    func enqueue(briefID: String, text: String, requestID: String, attachmentIds: [String] = []) async throws -> AskAcceptedMessage {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, text.utf16.count <= 20_000,
              !requestID.isEmpty, requestID.count <= 128 else { throw AskClientError.invalidInput }
        var body: [String: Any] = ["message": text, "requestId": requestID]
        // Whether the old server ignores unknown fields is unverified, so
        // the field is only sent when there are attachments to reference.
        if !attachmentIds.isEmpty { body["attachmentIds"] = attachmentIds }
        var request = try makeRequest(path: "/api/v1/briefs/\(component(briefID))/ask", method: "POST",
                                      body: body)
        request.setValue(requestID, forHTTPHeaderField: "Idempotency-Key")
        return try await json(request, status: 202, wireKind: knowsV2 ? "messageReceipt" : nil)
    }
    func uploadAttachment(fileURL: URL, mimeType: String) async throws -> String {
        let data: Data
        do { data = try Data(contentsOf: fileURL) } catch { throw AskClientError.invalidInput }
        let boundary = "AskAttachment-" + UUID().uuidString
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileURL.lastPathComponent)\"\r\n")
        append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(data)
        append("\r\n--\(boundary)--\r\n")
        var request = try makeRequest(path: "/api/v1/ask/attachments", method: "POST")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let response: AskAttachmentUploadResponse = try await json(request, status: 201)
        return response.attachmentId
    }
    func cancel(conversationID: String, executionID: String) async throws -> AskExecution {
        let request = try makeRequest(path: "/api/v1/ask/conversations/\(component(conversationID))/executions/\(component(executionID))/cancel", method: "POST")
        return try await json(request, status: 200, wireKind: knowsV2 ? "execution" : nil)
    }
    func decide(conversationID: String, proposalID: String, decision: String, requestID: String, expectedVersion: Int) async throws -> AskDecisionReceipt {
        guard ["approve", "reject"].contains(decision), expectedVersion > 0, expectedVersion <= 9_007_199_254_740_991,
              !requestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, requestID.utf16.count <= 128,
              requestID.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { throw AskClientError.invalidInput }
        var request = try makeRequest(path: "/api/v1/ask/conversations/\(component(conversationID))/proposals/\(component(proposalID))/decision", method: "POST")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["decision": decision, "requestId": requestID, "expectedVersion": expectedVersion])
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(requestID, forHTTPHeaderField: "Idempotency-Key")
        return try await json(request, status: 202, wireKind: "decision")
    }
    func receipt(conversationID: String, proposalID: String) async throws -> AskMinimalReceipt {
        let request = try makeRequest(path: "/api/v1/ask/conversations/\(component(conversationID))/proposals/\(component(proposalID))/receipt")
        return try await json(request, status: 200, wireKind: "minimal")
    }
    func download(conversationID: String, artifact: AskArtifact) async throws -> Data {
        guard artifact.conversationId == conversationID, artifact.bytes >= 0, artifact.bytes <= 2_097_152 else { throw AskClientError.tooLarge }
        let request = try makeRequest(path: "/api/v1/ask/conversations/\(component(conversationID))/files/\(component(artifact.id))")
        let (data, response) = try await response(request)
        guard response.statusCode == 200 else { throw failure(data, status: response.statusCode) }
        guard response.mimeType == "text/plain", data.count <= 2_097_152,
              String(data: data, encoding: .utf8) != nil else { throw AskClientError.protocolMismatch }
        return data
    }
    func eventRequest(conversationID: String, after: Int) throws -> URLRequest {
        var request = try makeRequest(path: "/api/v1/ask/conversations/\(component(conversationID))/events",
                                      query: [URLQueryItem(name: "after", value: String(max(0, after)))])
        request.timeoutInterval = 40
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(String(max(0, after)), forHTTPHeaderField: "Last-Event-ID")
        return request
    }
    private func component(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_"))) ?? ""
    }
    private func makeRequest(path: String, method: String = "GET", body: [String: Any]? = nil,
                             query: [URLQueryItem] = []) throws -> URLRequest {
        guard let token = credentials.token(), !token.isEmpty else { throw AskClientError.unauthorized }
        guard var parts = URLComponents(url: baseURL, resolvingAgainstBaseURL: false),
              ["http", "https"].contains(parts.scheme?.lowercased() ?? ""), parts.user == nil, parts.password == nil else {
            throw AskClientError.unavailable
        }
        parts.percentEncodedPath = path
        parts.queryItems = query.isEmpty ? nil : query
        parts.fragment = nil
        guard let url = parts.url else { throw AskClientError.unavailable }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = method
        request.timeoutInterval = 25
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }
    private func response(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do { return try await transport.send(request) }
        catch {
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw AskClientError.transport
        }
    }
    private func json<T: Decodable>(_ request: URLRequest, status: Int, wireKind: String? = nil) async throws -> T {
        let (data, response) = try await response(request)
        guard response.statusCode == status else {
            if (200..<300).contains(response.statusCode) { throw AskClientError.protocolMismatch }
            throw failure(data, status: response.statusCode)
        }
        do {
            if let wireKind { try AskV2Wire.validate(data, kind: wireKind) }
            if T.self == AskSnapshot.self {
                let value = try JSONDecoder().decode(AskValue.self, from: data)
                if value["protocolVersion"] == .number(2) { try AskV2Wire.validate(value, kind: "snapshot") }
            }
            return try JSONDecoder().decode(T.self, from: data)
        }
        catch { throw AskClientError.protocolMismatch }
    }
    private func failure(_ data: Data, status: Int) -> AskClientError {
        if status == 401 { return .unauthorized }
        if status == 404 { return .inaccessible }
        let envelope = try? JSONDecoder().decode(AskValue.self, from: data)
        return .server(envelope?["error"]["code"].string ?? "request_failed")
    }
}

/// The upload response: the server's id for the stored image, referenced by
/// `enqueue` as an `attachmentId`.
private struct AskAttachmentUploadResponse: Decodable {
    let attachmentId: String
}
