import Foundation
import Models

public struct FriendsPreview {
  public struct Avatar: Identifiable {
    public let id: UserId
    public let url: URL?
  }

  public let avatars: [Avatar]
  package let visibleNames: [String]
  public var names: String { visibleNames.joined(separator: ", ") }
  package let hasOthers: Bool

  public init(friends: [FriendSummary]) {
    let visible = Array(friends.prefix(Constants.limit))
    avatars = visible.map { Avatar(id: $0.id, url: $0.avatarURL) }
    visibleNames = visible.map(\.nickname.string)
    hasOthers = friends.count > visible.count
  }
}

private enum Constants {
  static let limit = 5
}
