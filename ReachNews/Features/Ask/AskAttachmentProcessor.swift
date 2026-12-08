import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Processes picked images into send-ready JPEGs: the long edge is capped
/// at 2048px, output is JPEG with quality stepping 0.85 → 0.5 until the
/// file fits in 5MB, and EXIF/GPS are stripped — the JPEG is encoded from
/// the raw CGImage, never from the source, so no metadata carries over.
/// Files land under Caches/AskAttachments/<requestId>/<id>.jpg.
/// Pure file work: no network, no server calls.
actor AskAttachmentProcessor {
    static let maxLongEdge: CGFloat = 2048
    static let maxBytes = 5 * 1024 * 1024
    static let maxCount = 4
    static let qualities: [CGFloat] = [0.85, 0.75, 0.65, 0.55, 0.5]

    enum Failure: Error, Equatable {
        case unsupportedType
        case decodeFailed
        case tooLarge
    }

    /// Validates, scales and encodes `data`, then writes the JPEG and
    /// returns its record. Throws `.unsupportedType` for non-images,
    /// `.decodeFailed` for unreadable images, and `.tooLarge` when even
    /// the lowest quality does not fit `maxBytes`.
    func process(
        _ data: Data,
        requestID: String,
        id: String = UUID().uuidString,
        maxBytes: Int = AskAttachmentProcessor.maxBytes,
        maxLongEdge: CGFloat = AskAttachmentProcessor.maxLongEdge
    ) throws -> AskPendingAttachment {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source),
              UTType(type as String)?.conforms(to: .image) == true else {
            throw Failure.unsupportedType
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxLongEdge),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Failure.decodeFailed
        }
        var encoded: Data?
        for quality in Self.qualities {
            let mutable = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(mutable, UTType.jpeg.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { continue }
            let bytes = mutable as Data
            encoded = bytes
            if bytes.count <= maxBytes { break }
        }
        guard let jpeg = encoded, jpeg.count <= maxBytes else { throw Failure.tooLarge }
        let directory = Self.tempDirectory(requestID: requestID)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(id + ".jpg")
        try jpeg.write(to: url, options: [.atomic])
        return AskPendingAttachment(
            id: id,
            relativePath: "AskAttachments/\(requestID)/\(id).jpg",
            mimeType: "image/jpeg",
            bytes: jpeg.count,
            status: .ready
        )
    }

    static func tempDirectory(requestID: String) -> URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AskAttachments", isDirectory: true)
            .appendingPathComponent(requestID, isDirectory: true)
    }

    /// Removes one request's temp files (on send success).
    static func removeTempFiles(requestID: String) {
        try? FileManager.default.removeItem(at: tempDirectory(requestID: requestID))
    }

    /// Removes every temp file (on revoke / identity change).
    static func removeAllTempFiles() {
        let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AskAttachments", isDirectory: true)
        try? FileManager.default.removeItem(at: root)
    }
}
