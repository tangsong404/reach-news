import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Downsamples before decoding the full image and normalizes EXIF orientation.
/// All callers upload real JPEG bytes, never raw HEIC bytes labelled as PNG.
enum AvatarImageProcessor {
    static let maximumPixelSize = 1024
    static let targetBytes = 512 * 1024
    static let maximumBytes = 2 * 1024 * 1024

    enum Failure: Error {
        case unreadableImage
        case cannotCompress
        var messageKey: String {
            switch self {
            case .unreadableImage: return "account.avatar.invalidImage"
            case .cannotCompress: return "account.avatar.compressFailed"
            }
        }
    }

    static func process(_ sourceData: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(sourceData as CFData,
            [kCGImageSourceShouldCache: false] as CFDictionary) else { throw Failure.unreadableImage }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Failure.unreadableImage
        }
        var smallest: Data?
        for quality in [0.88, 0.75, 0.60, 0.45, 0.30, 0.15] {
            let data = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
                throw Failure.cannotCompress
            }
            CGImageDestinationAddImage(destination, image,
                [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            guard CGImageDestinationFinalize(destination) else { continue }
            let encoded = data as Data
            smallest = encoded
            if encoded.count <= targetBytes { return encoded }
        }
        guard let smallest, smallest.count < maximumBytes else { throw Failure.cannotCompress }
        return smallest
    }
}
