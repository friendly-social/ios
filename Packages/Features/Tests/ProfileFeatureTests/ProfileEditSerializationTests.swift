import Foundation
import Models
@testable import ProfileApiLive
import Testing

struct ProfileEditSerializationTests {
  @Test func unchangedAvatarIsOmittedAndInterestsAreStillSent() throws {
    let json = try body(.unchanged)
    #expect(json["avatar"] == nil)
    let interests = try #require(json["interests"] as? [String: Any])
    #expect(interests["value"] as? [String] == ["coffee"])
  }

  @Test func removingAvatarSendsAnExplicitNull() throws {
    let json = try body(.removed)
    let avatar = try #require(json["avatar"] as? [String: Any])
    #expect(avatar["value"] is NSNull)
  }

  @Test func uploadedAvatarSendsItsDescriptor() throws {
    let descriptor = FileDescriptor(
      id: FileId(42),
      accessHash: try FileAccessHash(String(repeating: "a", count: 256))
    )
    let json = try body(.uploaded(descriptor))
    let field = try #require(json["avatar"] as? [String: Any])
    let avatar = try #require(field["value"] as? [String: Any])
    #expect(avatar["id"] as? Int == 42)
  }
}

private extension ProfileEditSerializationTests {
  private func body(_ avatar: ProfileAvatarChange) throws -> [String: Any] {
    let request = UserEditBody(
      nickname: "Name",
      description: "About",
      interests: ["coffee"],
      avatar: avatar,
      socialLink: nil
    )
    let data = try JSONEncoder().encode(request)
    return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }
}
