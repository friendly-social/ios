import Foundation

public struct FriendSummary: Identifiable, Sendable {
  public let id: UserId
  public let accessHash: UserAccessHash
  public let isFrozen: Bool
  public let nickname: Nickname
  public let avatarURL: URL?

  public init(_ user: UserDetails, avatarURL: (FileDescriptor) -> URL) {
    self.init(
      id: user.id,
      accessHash: user.accessHash,
      nickname: user.nickname,
      avatarURL: user.avatar.map(avatarURL),
      isFrozen: user.isFrozen
    )
  }

  public init(
    id: UserId,
    accessHash: UserAccessHash,
    nickname: Nickname,
    avatarURL: URL?,
    isFrozen: Bool = false
  ) {
    self.id = id
    self.accessHash = accessHash
    self.isFrozen = isFrozen
    self.nickname = nickname
    self.avatarURL = avatarURL
  }
}
