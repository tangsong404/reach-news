import XCTest
@testable import ReachNews

final class ChannelCreatorTests: XCTestCase {
    func testPublicCreatorDecodedWithoutChangingPermissions() throws {
        let data = Data("{\"id\":\"c\",\"name\":\"Public\",\"published\":true,\"owner\":\"subscriber\",\"creator\":{\"id\":\"u\",\"name\":\"昵称\",\"avatarUrl\":\"/api/v1/users/u/avatar\"}}".utf8)
        let channel = try JSONDecoder().decode(ChannelDTO.self, from: data).toDomain()
        XCTAssertEqual(channel.creator?.name, "昵称")
        XCTAssertFalse(channel.canEdit)
        XCTAssertEqual(channel.creator?.avatarURL(origin: URL(string: "https://example.test/api/v1")!)?.absoluteString, "https://example.test/api/v1/users/u/avatar")
    }

    func testNullAndPrivateResponseClearCreator() throws {
        for published in [true, false] {
            let json = "{\"id\":\"c\",\"name\":\"N\",\"published\":\(published),\"creator\":null}"
            XCTAssertNil(try JSONDecoder().decode(ChannelDTO.self, from: Data(json.utf8)).toDomain().creator)
        }
        let json = "{\"id\":\"c\",\"name\":\"N\",\"published\":false,\"creator\":{\"id\":\"u\",\"name\":\"Hidden\"}}"
        XCTAssertNil(try JSONDecoder().decode(ChannelDTO.self, from: Data(json.utf8)).toDomain().creator)
    }

    func testCreatorNeverWrittenInPatch() throws {
        let body = try JSONEncoder().encode(ChannelPatchBody(changes: ChannelChanges(name: "new")))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertNil(json["creator"])
    }
}
