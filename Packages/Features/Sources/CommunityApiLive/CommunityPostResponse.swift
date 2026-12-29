import CommunityRichTextCoding
import CommunityService
import Foundation

struct CommunityPostResponse: Decodable {
  let post: CommunityPost

  private enum CodingKeys: String, CodingKey {
    case id, accessHash, type, rich, owner, edited, instant, replyPreviews, sharedBy
    case isPrivate = "private"
    case newUnreadID = "newUnreadId"
  }

  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    let descriptor = PostDescriptor(
      id: try values.decode(Int64.self, forKey: .id),
      accessHash: try values.decode(String.self, forKey: .accessHash)
    )
    let instant = try values.decode(String.self, forKey: .instant)
    guard let date = (try? Date(instant, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
      ?? (try? Date(instant, strategy: .iso8601)) else {
      throw DecodingError.dataCorruptedError(forKey: .instant, in: values, debugDescription: "Invalid post timestamp")
    }
    let type = try values.decodeIfPresent(String.self, forKey: .type) ?? "plain"
    let replyPreviews = try values.decodeIfPresent(
      [CommunityPost.Owner].self,
      forKey: .replyPreviews
    ) ?? []
    let isPrivate = try values.decodeIfPresent(Bool.self, forKey: .isPrivate) ?? false
    let unread = try values.decodeIfPresent(Int64.self, forKey: .newUnreadID)
    switch type {
    case "plain":
      post = .published(.init(
        descriptor: descriptor,
        rich: try values.decode(CommunityRichTextResponse.self, forKey: .rich).rich,
        isPrivate: isPrivate,
        owner: try values.decode(CommunityPost.Owner.self, forKey: .owner),
        date: date,
        edited: try values.decode(Bool.self, forKey: .edited),
        newUnreadID: unread,
        replyPreviews: replyPreviews,
        sharedBy: try values.decodeIfPresent([CommunityPost.Owner].self, forKey: .sharedBy) ?? []
      ))
    case "deleted":
      post = .deleted(.init(
        descriptor: descriptor,
        date: date,
        isPrivate: isPrivate,
        newUnreadID: unread,
        replyPreviews: replyPreviews
      ))
    default:
      throw DecodingError.dataCorruptedError(forKey: .type, in: values, debugDescription: "Unknown post type")
    }
  }
}

struct CommunityPageResponse: Decodable {
  let data: [CommunityPostResponse]
  let nextId: String?

  var page: CommunityPage {
    .init(data: data.map(\.post), nextId: nextId)
  }
}

struct CommunityReplyResponse: Decodable {
  let reply: CommunityReply

  private enum CodingKeys: String, CodingKey { case type, post, thread }

  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    switch try values.decode(String.self, forKey: .type) {
    case "single":
      reply = .single(try values.decode(CommunityPostResponse.self, forKey: .post).post)
    case "thread":
      let posts = try values.decode([CommunityPostResponse].self, forKey: .thread).map(\.post)
      guard !posts.isEmpty else {
        throw DecodingError.dataCorruptedError(forKey: .thread, in: values, debugDescription: "Empty reply thread")
      }
      reply = .thread(posts)
    default:
      throw DecodingError.dataCorruptedError(forKey: .type, in: values, debugDescription: "Unknown reply type")
    }
  }
}

struct CommunityReplyPageResponse: Decodable {
  let data: [CommunityReplyResponse]
  let nextId: String?

  var page: CommunityReplyPage {
    .init(data: data.map(\.reply), nextId: nextId)
  }
}

struct CommunityPostDetailsResponse: Decodable {
  let post: CommunityPostResponse
  let upstream: [CommunityPostResponse]
  let replies: CommunityReplyPageResponse

  var details: CommunityPostDetails {
    .init(post: post.post, upstream: upstream.map(\.post), replies: replies.page)
  }
}
