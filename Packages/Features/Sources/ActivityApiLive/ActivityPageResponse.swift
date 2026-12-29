import ActivityService
import CommunityRichTextCoding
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
    let from: CommunityPost.Owner?
    let isMutual: Bool?
  }

  struct PostResponse: Decodable {
    enum Kind: String, Decodable { case plain, deleted }

    let type: Kind?
    let id: Int64
    let accessHash: String
    let instant: String
    let rich: CommunityRichTextResponse?
    let owner: CommunityPost.Owner?
    let edited: Bool?
    let newUnreadId: Int64?
    let `private`: Bool?

    func value() throws -> CommunityPost {
      let descriptor = PostDescriptor(id: id, accessHash: accessHash)
      let date = try parseDate(instant)
      let isPrivate = self.private ?? false
      if type == .deleted {
        return .deleted(.init(
          descriptor: descriptor,
          date: date,
          isPrivate: isPrivate,
          newUnreadID: newUnreadId
        ))
      }
      guard let rich, let owner, let edited else { throw ActivityError.invalidResponse }
      return .published(.init(
        descriptor: descriptor,
        rich: rich.rich,
        isPrivate: isPrivate,
        owner: owner,
        date: date,
        edited: edited,
        newUnreadID: newUnreadId
      ))
    }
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
      content = isMutual ? .friendRequestAccepted(from: from) : .friendRequest(from: from)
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
