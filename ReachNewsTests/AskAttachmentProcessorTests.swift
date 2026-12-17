import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import ReachNews

final class AskAttachmentProcessorTests: XCTestCase {
    private let processor = AskAttachmentProcessor()
    private let requestID = "test-\(UUID().uuidString)"

    override func tearDown() async throws {
        AskAttachmentProcessor.removeTempFiles(requestID: requestID)
        try await super.tearDown()
    }

    /// A noisy image, so the JPEG is not trivially tiny.
    private func noisyImageData(width: Int, height: Int) -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
        let image = renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for _ in 0..<300 {
                let x = CGFloat.random(in: 0..<CGFloat(width))
                let y = CGFloat.random(in: 0..<CGFloat(height))
                UIColor(white: CGFloat.random(in: 0...1), alpha: 1).setFill()
                context.fill(CGRect(x: x, y: y, width: 24, height: 24))
            }
        }
        return image.jpegData(compressionQuality: 0.9)!
    }

    /// A JPEG that carries EXIF and GPS metadata, so the stripping can be
    /// verified for real rather than assumed.
    private func imageDataWithMetadata(width: Int, height: Int) -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
        let image = renderer.image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        let properties: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:04 00:00:00"],
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 37.7749,
                kCGImagePropertyGPSLongitude: -122.4194,
            ],
        ]
        CGImageDestinationAddImage(destination, image.cgImage!, properties as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return data as Data
    }

    func testScalesLongEdgeTo2048AndWritesJPEG() async throws {
        let attachment = try await processor.process(noisyImageData(width: 3000, height: 2000), requestID: requestID)
        XCTAssertEqual(attachment.mimeType, "image/jpeg")
        XCTAssertEqual(attachment.status, .ready)
        XCTAssertTrue(attachment.bytes <= AskAttachmentProcessor.maxBytes)
        XCTAssertTrue(FileManager.default.fileExists(atPath: attachment.fileURL.path))
        let stored = try Data(contentsOf: attachment.fileURL)
        XCTAssertEqual(stored[0], 0xFF)
        XCTAssertEqual(stored[1], 0xD8)
        let source = CGImageSourceCreateWithData(stored as CFData, nil)!
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        XCTAssertLessThanOrEqual(max(image.width, image.height), 2048)
    }

    func testStripsExifAndGPS() async throws {
        let input = imageDataWithMetadata(width: 800, height: 600)
        let inputProperties = CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithData(input as CFData, nil)!, 0, nil) as? [String: Any]
        XCTAssertNotNil(inputProperties?[kCGImagePropertyExifDictionary as String])
        XCTAssertNotNil(inputProperties?[kCGImagePropertyGPSDictionary as String])

        let attachment = try await processor.process(input, requestID: requestID)
        let stored = try Data(contentsOf: attachment.fileURL)
        let properties = CGImageSourceCopyPropertiesAtIndex(CGImageSourceCreateWithData(stored as CFData, nil)!, 0, nil) as? [String: Any]
        // ImageIO synthesises a minimal {Exif} dict (ColorSpace, pixel
        // dimensions) for every JPEG, so the check is that the original
        // Exif field is gone, not that the dict is empty. GPS must be
        // fully absent.
        let exif = properties?[kCGImagePropertyExifDictionary as String] as? [String: Any]
        XCTAssertNil(exif?[kCGImagePropertyExifDateTimeOriginal as String])
        XCTAssertNil(properties?[kCGImagePropertyGPSDictionary as String])
    }

    func testTooLargeWhenTheBudgetIsTiny() async {
        do {
            _ = try await processor.process(noisyImageData(width: 800, height: 600), requestID: requestID, maxBytes: 100)
            XCTFail("expected tooLarge")
        } catch let failure as AskAttachmentProcessor.Failure {
            XCTAssertEqual(failure, .tooLarge)
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testNonImageDataIsUnsupported() async {
        do {
            _ = try await processor.process(Data("not an image".utf8), requestID: requestID)
            XCTFail("expected unsupportedType")
        } catch let failure as AskAttachmentProcessor.Failure {
            XCTAssertEqual(failure, .unsupportedType)
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testRemoveTempFilesDeletesTheRequestFolder() async throws {
        let attachment = try await processor.process(noisyImageData(width: 100, height: 100), requestID: requestID)
        XCTAssertTrue(FileManager.default.fileExists(atPath: attachment.fileURL.path))
        AskAttachmentProcessor.removeTempFiles(requestID: requestID)
        XCTAssertFalse(FileManager.default.fileExists(atPath: attachment.fileURL.path))
    }

    func testPendingAttachmentRoundTripsThroughTheJournalShape() throws {
        let attachment = AskPendingAttachment(
            id: "a1", relativePath: "AskAttachments/r1/a1.jpg",
            mimeType: "image/jpeg", bytes: 1234, status: .ready)
        let message = AskPendingMessage(id: "r1", text: "hi", attachments: [attachment])
        let data = try JSONEncoder().encode(message)
        let decoded = try JSONDecoder().decode(AskPendingMessage.self, from: data)
        XCTAssertEqual(decoded.attachments, [attachment])

        // Old journal entries without the key decode as an empty array.
        let legacy = try JSONDecoder().decode(
            AskPendingMessage.self,
            from: Data("{\"id\":\"r1\",\"text\":\"hi\"}".utf8))
        XCTAssertEqual(legacy.attachments, [])
    }
}
