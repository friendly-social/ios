import Models
import ProfileApi
import UserDetailsCoding

struct UserEditBody: Encodable {
  let nickname: Field<String>
  let description: Field<String>
  let interests: Field<[String]>
  let socialLink: Field<String?>
  let avatar: Field<FileDescriptorDTO?>?

  init(
    nickname: String,
    description: String,
    interests: [String],
    avatar: ProfileAvatarChange,
    socialLink: String?
  ) {
    self.nickname = Field(value: nickname)
    self.description = Field(value: description)
    self.interests = Field(value: interests)
    self.socialLink = Field(value: socialLink)
    switch avatar {
    case .unchanged: self.avatar = nil
    case .removed: self.avatar = Field(value: nil)
    case let .uploaded(descriptor): self.avatar = Field(value: FileDescriptorDTO(descriptor))
    }
  }
}

struct Field<Value: Encodable>: Encodable { let value: Value }

struct ProfileDetailsDTO: Decodable {
  private let user: ProfileUserDTO
  let commonFriends: [UserDetailsDTO]?

  func details() throws -> ProfileDetails {
    ProfileDetails(
      user: try user.details.userDetails(), friendship: user.friendship,
      commonFriends: try (commonFriends ?? []).map { try $0.userDetails() })
  }
}

private struct ProfileUserDTO: Decodable {
  let details: UserDetailsDTO
  let friendship: Friendship

  init(from decoder: any Decoder) throws {
    details = try UserDetailsDTO(from: decoder)
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let rawValue = try container.decode(String.self, forKey: .friendship)
    guard let friendship = Friendship(rawValue: rawValue) else {
      throw DecodingError.dataCorruptedError(forKey: .friendship, in: container,
        debugDescription: "Unknown friendship status: \(rawValue)")
    }
    self.friendship = friendship
  }

  private enum CodingKeys: String, CodingKey { case friendship }
}
