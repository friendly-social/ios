import CustomDump
import Foundation
import Models
import ProfileApi
@testable import ProfileApiLive
@testable import ProfileFeature
import Testing

struct ProfileDetailsTests {
  @Test(arguments: ["friends", "incomingRequest", "outgoingRequest", "outgoingDecline", "none"])
  func decodesFriendshipAndFriendsWithoutAvatars(_ friendship: String) throws {
    let result = try decode(friendship)
    expectNoDifference(result.friendship.rawValue, friendship)
    expectNoDifference(result.commonFriends.map(\.nickname.string), ["Anna"])
    #expect(result.commonFriends[0].avatar == nil)
  }

  @Test(arguments: [true, false, nil] as [Bool?])
  func showsSnowflakeOnlyForFrozenUsers(_ frozen: Bool?) throws {
    let profile = try decode("friends", isFrozen: frozen)
    for person in [profile.user] + profile.commonFriends {
      #expect(person.isFrozen == (frozen == true))
      let name = person.nickname.displayName(isFrozen: person.isFrozen)
      #expect(name == (frozen == true ? "Anna ❄️" : "Anna"))
    }
  }

  @Test func rejectsUnknownFriendshipAtApiBoundary() throws {
    #expect(throws: DecodingError.self) { try decode("unknown") }
  }

  @Test(arguments: [1025, 1063, 10_240])
  func acceptsServerDescriptionsBeyondThePreviousLimit(_ length: Int) throws {
    let description = String(repeating: "a", count: length)
    let result = try decode("friends", description: description)
    #expect(result.user.description.string == description)
    #expect(result.commonFriends[0].description.string == description)
  }

  @Test func rejectsDescriptionsBeyondTheServerLimit() {
    #expect(throws: UserDescription.Error.self) {
      try UserDescription(String(repeating: "a", count: 10_241))
    }
  }
}

private extension ProfileDetailsTests {
  private func decode(
    _ friendship: String,
    description: String = "Hello",
    isFrozen: Bool? = nil
  ) throws -> ProfileDetails {
    let hash = String(repeating: "a", count: 256)
    var user: [String: Any] = [
      "id": 1, "accessHash": hash, "nickname": "Anna", "description": description,
      "interests": ["Coffee"], "avatar": NSNull(), "socialLink": NSNull(),
      "email": NSNull(), "friendship": friendship,
    ]
    user["isFrozen"] = isFrozen
    let json = try JSONSerialization.data(withJSONObject: ["user": user, "commonFriends": [user]])
    return try JSONDecoder().decode(ProfileDetailsDTO.self, from: json).details()
  }
}
