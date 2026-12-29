import Models

package struct UserDetailsDTO: Decodable {
  private let id: Int64
  private let accessHash: String
  private let isFrozen: Bool?
  private let nickname: String
  private let description: String
  private let interests: [String]
  private let avatar: FileDescriptorDTO?
  private let socialLink: String?
  private let email: String?

  package func userDetails() throws -> UserDetails {
    try UserDetails(
      id: UserId(id),
      accessHash: UserAccessHash(accessHash),
      nickname: Nickname(nickname),
      description: UserDescription(description),
      interests: interests.map(Interest.init),
      avatar: avatar?.descriptor(),
      socialLink: socialLink.map(SocialLink.init),
      email: email,
      isFrozen: isFrozen ?? false
    )
  }
}

package struct FileDescriptorDTO: Codable {
  private let id: Int64
  private let accessHash: String

  package init(_ descriptor: FileDescriptor) {
    id = descriptor.id.int64
    accessHash = descriptor.accessHash.string
  }

  func descriptor() throws -> FileDescriptor {
    try FileDescriptor(id: FileId(id), accessHash: FileAccessHash(accessHash))
  }
}
