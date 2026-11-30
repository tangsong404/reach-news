import XCTest
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import ReachNews

final class AvatarImageTests: XCTestCase {
    private func imageData(width: Int = 3000, height: Int = 2000, orientation: Int? = nil) -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: {
            let format = UIGraphicsImageRendererFormat(); format.scale = 1; return format
        }()).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        guard let orientation else { return image.pngData()! }
        let output = NSMutableData()
        let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image.cgImage!, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        CGImageDestinationFinalize(destination)
        return output as Data
    }

    func testLargeImageDownsamplesIntoJPEGWithinLimit() throws {
        let data = try AvatarImageProcessor.process(imageData())
        XCTAssertLessThan(data.count, AvatarImageProcessor.maximumBytes)
        XCTAssertEqual(Array(data.prefix(2)), [0xFF, 0xD8])
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try XCTUnwrap(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try XCTUnwrap(properties[kCGImagePropertyPixelHeight] as? Int)
        XCTAssertLessThanOrEqual(max(width, height), 1024)
    }

    func testOrientationBakedIntoThumbnailPixels() throws {
        let data = try AvatarImageProcessor.process(imageData(width: 800, height: 400, orientation: 6))
        let decoded = try XCTUnwrap(UIImage(data: data))
        XCTAssertGreaterThan(decoded.size.height, decoded.size.width)
        XCTAssertEqual(decoded.imageOrientation, .up)
    }

    func testInvalidImageRejectedBeforeUpload() {
        XCTAssertThrowsError(try AvatarImageProcessor.process(Data([0, 1, 2])))
    }

    @MainActor
    func testUploadPublishesPreviewAndRefreshesSameURLRevision() async throws {
        let credentials = InMemoryCredentials(token: "fixture", expiresAt: Date.distantFuture)
        var uploadCount = 0
        let transport = StubTransport { request in
            if request.httpMethod == "POST" {
                uploadCount += 1
                if uploadCount > 2 {
                    return (413, Data("{\"error\":{\"code\":\"avatar_too_large\",\"message\":\"服务端拒绝此图片\"}}".utf8))
                }
                XCTAssertEqual(request.url?.path, "/api/v1/me/avatar")
                let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
                XCTAssertTrue(body.contains("filename=\"avatar.jpg\""))
                XCTAssertTrue(body.contains("Content-Type: image/jpeg"))
                return (200, Data("{\"avatarUrl\":\"/api/v1/users/u/avatar\"}".utf8))
            }
            return (200, Data("{\"id\":\"u\",\"name\":\"User\",\"tier\":\"free\",\"avatarUrl\":\"/api/v1/users/u/avatar\"}".utf8))
        }
        let client = APIClient(baseURL: URL(string: "https://example.test")!, transport: transport, credentials: credentials)
        let preferences = InMemoryPreferences()
        let session = SessionStore(credentials: credentials, preferences: preferences, makeClient: { _ in client })
        session.applyProfileForTesting(UserProfile(id: "u", name: "User", email: nil, tier: "free", avatarURLPath: "/api/v1/users/u/avatar", channelCount: 0))
        let profile = ProfileStore(session: session, preferences: preferences)
        let oldURL = profile.avatarURL
        let firstOK = await session.uploadAvatar(imageData: imageData(width: 100, height: 100))
        XCTAssertTrue(firstOK)
        XCTAssertNotNil(profile.avatarPreviewData)
        XCTAssertNotEqual(profile.avatarURL, oldURL)
        XCTAssertTrue(profile.avatarURL?.query?.contains("avatarRevision=") == true)
        let revision = session.avatarRevision
        let secondOK = await session.uploadAvatar(imageData: imageData(width: 120, height: 100))
        XCTAssertTrue(secondOK)
        XCTAssertNotEqual(session.avatarRevision, revision)
        let lastPreview = session.avatarPreviewData
        let lastRevision = session.avatarRevision
        let rejected = await session.uploadAvatar(imageData: imageData(width: 140, height: 100))
        XCTAssertFalse(rejected)
        XCTAssertEqual(session.avatarPreviewData, lastPreview, "A rejected upload must keep the previously successful avatar")
        XCTAssertEqual(session.avatarRevision, lastRevision)
        XCTAssertEqual(session.avatarUploadError, "服务端拒绝此图片")
        let invalid = await session.uploadAvatar(imageData: Data([0, 1, 2]))
        XCTAssertFalse(invalid)
        XCTAssertEqual(uploadCount, 3, "Invalid source must fail before any HTTP upload")
        XCTAssertEqual(session.avatarPreviewData, lastPreview)
        session.handleUnauthorized()
        XCTAssertNil(session.avatarPreviewData)
        XCTAssertEqual(session.avatarRevision, "")
    }
}
