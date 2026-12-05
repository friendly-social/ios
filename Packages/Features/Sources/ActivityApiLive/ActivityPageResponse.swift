import ActivityService
import CommunityService
import Foundation

struct ActivityPageResponse: Decodable {
  let data: [EventResponse]
  let nextId: String?

  func events() throws -> [ActivityEvent] {
    try data.compactMap { try $0.map() }
  }

  struct EventResponse: Decodable {
    let type: String
    let id: Int64
    let instant: String
    let isRead: Bool
    let post: PostResponse?
    let commonDenominator: PostDescriptor?
    let from: OwnerResponse?
    let isMutual: Bool?
  }

  struct PostResponse: Decodable {
    enum Kind: String, Decodable { case plain, deleted }

    let type: Kind?
    let id: Int64
    let accessHash: String
    let instant: String
    let rich: RichResponse?
    let owner: OwnerResponse?
    let edited: Bool?

    func value() throws -> CommunityPost {
      let descriptor = PostDescriptor(id: id, accessHash: accessHash)
      let date = try parseDate(instant)
      if type == .deleted { return .deleted(.init(descriptor: descriptor, date: date)) }
      guard let rich, let owner, let edited else { throw ActivityError.invalidResponse }
      return .published(.init(
        descriptor: descriptor, rich: rich.value, owner: owner.value, date: date, edited: edited))
    }
  }

  struct RichResponse: Decodable {
    let markdown: String
    let entities: [String: EntityResponse]

    var value: CommunityRichText {
      .init(markdown: markdown, entities: entities.mapValues { .mention($0.user.value) })
    }
  }

  struct EntityResponse: Decodable {
    enum Kind: String, Decodable { case mention }

    let type: Kind
    let user: OwnerResponse
  }

  struct OwnerResponse: Decodable {
    let id: Int64
    let accessHash: String
    let nickname: String
    let avatar: AvatarResponse?

    var value: CommunityPost.Owner {
      .init(id: id, accessHash: accessHash, nickname: nickname,
            avatar: avatar.map { .init(id: $0.id, accessHash: $0.accessHash) })
    }
  }

  struct AvatarResponse: Decodable {
    let id: Int64
    let accessHash: String
  }
}

private extension ActivityPageResponse.EventResponse {
  func map() throws -> ActivityEvent? {
    let content: ActivityEvent.Content
    switch type {
    case "new_reply":
      guard let post, post.type != .deleted else { throw ActivityError.invalidResponse }
      content = .reply(try post.value())
    case "mention":
      guard let post, post.type != .deleted else { throw ActivityError.invalidResponse }
      content = .mention(try post.value())
    case "indirect_replies":
      guard let post, let commonDenominator else { throw ActivityError.invalidResponse }
      content = .indirectReplies(post: try post.value(), commonDenominator: commonDenominator)
    case "new_request":
      guard let from, let isMutual else { throw ActivityError.invalidResponse }
      content = isMutual ? .friendRequestAccepted(from: from.value) : .friendRequest(from: from.value)
    default: return nil
    }
    return .init(id: id, date: try parseDate(instant), isRead: isRead, content: content)
  }
}

private func parseDate(_ value: String) throws -> Date {
  guard let date = (try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    ?? (try? Date(value, strategy: .iso8601)) else { throw ActivityError.invalidResponse }
  return date
}
