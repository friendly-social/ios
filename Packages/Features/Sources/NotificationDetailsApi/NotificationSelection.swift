import Foundation
import Models

public struct NotificationSelection: Hashable, Sendable {
  public let id: Int64
  public let context: NotificationContext?

  public init?(userInfo: [AnyHashable: Any]) {
    guard let value = userInfo["id"] as? String, let id = Int64(value), id > 0 else { return nil }
    let encoded = userInfo[NotificationContext.userInfoKey] as? String
    self.init(id: id, context: encoded.flatMap { NotificationContext(encoded: $0) })
  }

  public init(id: Int64, context: NotificationContext? = nil) {
    self.id = id
    self.context = context
  }
}

public struct NotificationContext: Codable, Hashable, Sendable {
  static let userInfoKey = "friendly.context"

  private let version: Int
  private let notificationID: Int64
  private let accountID: Int64
  private let kind: Kind
  private let targetID: Int64
  private let accessHash: String

  public init(notificationID: Int64, accountID: Int64, target: NotificationTarget) {
    version = 1
    self.notificationID = notificationID
    self.accountID = accountID
    switch target {
    case let .profile(id, accessHash):
      kind = .profile
      targetID = id.int64
      self.accessHash = accessHash.string
    case let .reply(id, accessHash):
      kind = .reply
      targetID = id
      self.accessHash = accessHash
    case let .mention(id, accessHash):
      kind = .mention
      targetID = id
      self.accessHash = accessHash
    }
  }

  init?(encoded: String) {
    guard let context = try? JSONDecoder().decode(Self.self, from: Data(encoded.utf8)) else {
      return nil
    }
    self = context
  }

  package func store(in userInfo: inout [AnyHashable: Any]) {
    guard let data = try? JSONEncoder().encode(self) else { return }
    userInfo[Self.userInfoKey] = String(decoding: data, as: UTF8.self)
  }

  public func target(notificationID: Int64, accountID: Int64) -> NotificationTarget? {
    guard version == 1, self.notificationID == notificationID,
          self.accountID == accountID, targetID > 0, !accessHash.isEmpty else { return nil }
    switch kind {
    case .profile:
      guard let hash = try? UserAccessHash(accessHash) else { return nil }
      return .profile(id: UserId(targetID), accessHash: hash)
    case .reply: return .reply(id: targetID, accessHash: accessHash)
    case .mention: return .mention(id: targetID, accessHash: accessHash)
    }
  }
}

private extension NotificationContext {
  private enum Kind: String, Codable {
    case profile
    case reply
    case mention
  }
}
