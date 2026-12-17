import Foundation

struct AskStreamFrame: Equatable {
    let id: String?
    let event: String
    let data: Data
}

/// Byte-fragment safe SSE parser; event IDs may skip. Comments are transport heartbeats, not messages.
struct AskSSEParser {
    private var buffer = Data()
    private var lines: [String] = []
    private var event = "message"
    private var id: String?
    private var frameBytes = 0
    mutating func append(_ data: Data) throws -> [AskStreamFrame] {
        buffer.append(data)
        guard buffer.count + frameBytes <= 1_048_576 else { throw AskClientError.tooLarge }
        var frames: [AskStreamFrame] = []
        while let newline = buffer.firstIndex(of: 10) {
            var lineData = buffer[..<newline]
            if lineData.last == 13 { lineData = lineData.dropLast() }
            guard let line = String(data: lineData, encoding: .utf8) else { throw AskClientError.protocolMismatch }
            buffer.removeSubrange(...newline)
            if line.isEmpty {
                if !lines.isEmpty {
                    frames.append(AskStreamFrame(id: id, event: event, data: Data(lines.joined(separator: "\n").utf8)))
                }
                lines = []; event = "message"; id = nil; frameBytes = 0
                continue
            }
            if line.hasPrefix(":") { continue }
            let split = line.firstIndex(of: ":")
            let field = split.map { String(line[..<$0]) } ?? line
            var value = split.map { String(line[line.index(after: $0)...]) } ?? ""
            if value.first == " " { value.removeFirst() }
            switch field {
            case "data": lines.append(value); frameBytes += line.utf8.count
            case "event": event = value
            case "id": if !value.contains("\0") { id = value }
            default: break
            }
            guard frameBytes <= 1_048_576 else { throw AskClientError.tooLarge }
        }
        return frames
    }
}

protocol AskEventStreaming {
    func frames(for request: URLRequest) -> AsyncThrowingStream<AskStreamFrame, Error>
}

struct AskURLSessionEventStream: AskEventStreaming {
    func frames(for request: URLRequest) -> AsyncThrowingStream<AskStreamFrame, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.httpCookieStorage = nil
                configuration.urlCredentialStorage = nil
                configuration.timeoutIntervalForResource = 45
                let session = URLSession(configuration: configuration, delegate: AskNoRedirects(), delegateQueue: nil)
                defer { session.invalidateAndCancel() }
                do {
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let response = response as? HTTPURLResponse else { throw AskClientError.protocolMismatch }
                    if response.statusCode == 401 { throw AskClientError.unauthorized }
                    if response.statusCode == 404 { throw AskClientError.inaccessible }
                    guard response.statusCode == 200, response.mimeType == "text/event-stream" else { throw AskClientError.protocolMismatch }
                    var parser = AskSSEParser()
                    var chunk = Data()
                    for try await byte in bytes {
                        try Task.checkCancellation()
                        chunk.append(byte)
                        if byte == 10 || chunk.count >= 4096 {
                            for frame in try parser.append(chunk) { continuation.yield(frame) }
                            chunk.removeAll(keepingCapacity: true)
                        }
                    }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

private final class AskNoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
