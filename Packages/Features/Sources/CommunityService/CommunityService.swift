import DependenciesMacros
import Foundation
import Models

@DependencyClient
public struct CommunityService: Sendable {
  public var publish: @Sendable (_ post: CommunityPostSubmission) async throws -> PostDescriptor
  public var list: @Sendable (String?) async throws -> CommunityPage
  public var authorPosts: @Sendable (
    _ profile: ProfileSelection,
    _ cursor: String?
  ) async throws -> CommunityPage
  public var edit: @Sendable (
    _ id: Int64,
    _ rich: CommunityRichText
  ) async throws -> CommunityPost = { _, _ in
    throw CommunityError.unavailable
  }
  public var delete: @Sendable (Int64) async throws -> Void = { _ in throw CommunityError.unavailable }
  public var reply: @Sendable (
    _ parent: CommunityReplyTarget,
    _ rich: CommunityRichText
  ) async throws -> PostDescriptor = { _, _ in throw CommunityError.unavailable }
  public var details: @Sendable (PostDescriptor) async throws -> CommunityPostDetails = { _ in throw CommunityError.unavailable }
  public var share: @Sendable (_ post: PostDescriptor) async throws -> Void
  public var unshare: @Sendable (_ post: PostDescriptor) async throws -> Void
  public var markRead: @Sendable (PostDescriptor) async throws -> Void = { _ in throw CommunityError.unavailable }
  public var replies: @Sendable (PostDescriptor, String) async throws -> CommunityReplyPage = { _, _ in throw CommunityError.unavailable }
}

package extension CommunityService {
  // A full sharedBy preview can omit the viewer. Their own feed is authoritative.
  func hasReposted(_ descriptor: PostDescriptor) async throws -> Bool {
    var cursor: String?
    var visited = Set<String>()
    repeat {
      try Task.checkCancellation()
      let page = try await authorPosts(profile: .current, cursor: cursor)
      if page.data.contains(where: { $0.descriptor == descriptor }) { return true }
      guard let next = page.nextId, visited.insert(next).inserted else { return false }
      cursor = next
    } while true
  }
}

public struct CommunityPostSubmission: Sendable, Equatable {
  public let rich: CommunityRichText
  public let isPrivate: Bool

  public init(rich: CommunityRichText, isPrivate: Bool = false) {
    self.rich = rich
    self.isPrivate = isPrivate
  }
}

public struct CommunityReplyTarget: Encodable, Sendable, Equatable {
  public let post: PostDescriptor
  public let continueThread: Bool

  public init(post: PostDescriptor, continueThread: Bool) {
    self.post = post
    self.continueThread = continueThread
  }
}

public struct PostDescriptor: Codable, Sendable, Hashable {
  public let id: Int64
  public let accessHash: String

  public init(id: Int64, accessHash: String) {
    self.id = id
    self.accessHash = accessHash
  }
}

public struct CommunityRichText: Sendable, Equatable {
  public enum Entity: Codable, Sendable, Equatable {
    case mention(CommunityPost.Owner)

    package var mentionedUser: CommunityPost.Owner {
      switch self {
      case let .mention(user): user
      }
    }
  }

  public let markdown: String
  public let entities: [String: Entity]

  public init(markdown: String, entities: [String: Entity] = [:]) {
    self.markdown = markdown
    self.entities = entities
  }
}

package extension Dictionary where Key == String, Value == CommunityRichText.Entity {
  func highlightsMention(_ id: String, viewerID: Int64?) -> Bool {
    guard let viewerID else { return false }
    return self[id]?.mentionedUser.id == viewerID
  }

  var mentionNames: [String: String] { mapValues(\.mentionedUser.nickname) }
}

public enum CommunityPost: Sendable, Equatable, Identifiable {
  case published(PublishedPost)
  case deleted(DeletedPost)
  case awaitingDetails(NewlyPublishedPost)

  public struct Owner: Codable, Sendable, Equatable {
    public let nickname: String
    public let id: Int64
    public let accessHash: String
    public let avatar: Avatar?

    public init(id: Int64, accessHash: String, nickname: String, avatar: Avatar? = nil) {
      self.id = id
      self.accessHash = accessHash
      self.nickname = nickname
      self.avatar = avatar
    }

    public struct Avatar: Codable, Sendable, Equatable {
      public let id: Int64
      public let accessHash: String

      public init(id: Int64, accessHash: String) {
        self.id = id
        self.accessHash = accessHash
      }
    }
  }

  public struct PublishedPost: Sendable, Equatable {
    public let descriptor: PostDescriptor
    public let isPrivate: Bool
    public let rich: CommunityRichText
    public var text: String { rich.markdown }
    public let owner: Owner
    public let date: Date
    public var edited: Bool
    public var newUnreadID: Int64?
    public let replyPreviews: [Owner]
    public var sharedBy: [Owner]

    public init(
      descriptor: PostDescriptor,
      text: String,
      owner: Owner,
      date: Date,
      edited: Bool,
      newUnreadID: Int64? = nil,
      replyPreviews: [Owner] = []
    ) {
      self.init(
        descriptor: descriptor,
        rich: .init(markdown: text),
        owner: owner,
        date: date,
        edited: edited,
        newUnreadID: newUnreadID,
        replyPreviews: replyPreviews
      )
    }

    public init(
      descriptor: PostDescriptor,
      rich: CommunityRichText,
      isPrivate: Bool = false,
      owner: Owner,
      date: Date,
      edited: Bool,
      newUnreadID: Int64? = nil,
      replyPreviews: [Owner] = [],
      sharedBy: [Owner] = []
    ) {
      self.descriptor = descriptor
      self.rich = rich
      self.isPrivate = isPrivate
      self.owner = owner
      self.date = date
      self.edited = edited
      self.newUnreadID = newUnreadID
      self.replyPreviews = replyPreviews
      self.sharedBy = sharedBy
    }
  }

  public struct DeletedPost: Sendable, Equatable {
    public let descriptor: PostDescriptor
    public let isPrivate: Bool
    public let date: Date
    public var newUnreadID: Int64?
    public let replyPreviews: [Owner]

    public init(
      descriptor: PostDescriptor,
      date: Date,
      isPrivate: Bool = false,
      newUnreadID: Int64? = nil,
      replyPreviews: [Owner] = []
    ) {
      self.isPrivate = isPrivate
      self.descriptor = descriptor
      self.date = date
      self.newUnreadID = newUnreadID
      self.replyPreviews = replyPreviews
    }
  }

  public struct NewlyPublishedPost: Sendable, Equatable {
    public let descriptor: PostDescriptor
    public let isPrivate: Bool
    public let rich: CommunityRichText
    public var text: String { rich.markdown }
    public var edited: Bool
    public let owner: Owner?
    public let date: Date?

    public init(
      descriptor: PostDescriptor, text: String, edited: Bool = false,
      owner: Owner? = nil, date: Date? = nil
    ) {
      self.init(
        descriptor: descriptor,
        rich: .init(markdown: text),
        edited: edited,
        owner: owner,
        date: date
      )
    }

    public init(
      descriptor: PostDescriptor,
      rich: CommunityRichText,
      isPrivate: Bool = false,
      edited: Bool = false,
      owner: Owner? = nil,
      date: Date? = nil
    ) {
      self.rich = rich
      self.isPrivate = isPrivate
      self.descriptor = descriptor
      self.edited = edited
      self.owner = owner
      self.date = date
    }
  }

  public var descriptor: PostDescriptor {
    switch self {
    case let .published(post): post.descriptor
    case let .deleted(post): post.descriptor
    case let .awaitingDetails(post): post.descriptor
    }
  }

  public var id: Int64 { descriptor.id }
  public var accessHash: String { descriptor.accessHash }

  public var isPrivate: Bool {
    switch self {
    case let .published(post): post.isPrivate
    case let .awaitingDetails(post): post.isPrivate
    case let .deleted(post): post.isPrivate
    }
  }

  public var newUnreadID: Int64? {
    get {
      switch self {
      case let .published(post): post.newUnreadID
      case let .deleted(post): post.newUnreadID
      case .awaitingDetails: nil
      }
    }
    set {
      switch self {
      case var .published(post):
        post.newUnreadID = newValue
        self = .published(post)
      case var .deleted(post):
        post.newUnreadID = newValue
        self = .deleted(post)
      case .awaitingDetails: break
      }
    }
  }

  public var replyPreviews: [Owner] {
    switch self {
    case let .published(post): post.replyPreviews
    case let .deleted(post): post.replyPreviews
    case .awaitingDetails: []
    }
  }

  public var text: String? {
    switch self {
    case let .published(post): post.text
    case let .awaitingDetails(post): post.text
    case .deleted: nil
    }
  }

  public var rich: CommunityRichText? {
    switch self {
    case let .published(post): post.rich
    case let .awaitingDetails(post): post.rich
    case .deleted: nil
    }
  }

  public var owner: Owner? {
    switch self {
    case let .published(post): post.owner
    case let .awaitingDetails(post): post.owner
    case .deleted: nil
    }
  }

  public var date: Date? {
    switch self {
    case let .published(post): post.date
    case let .deleted(post): post.date
    case let .awaitingDetails(post): post.date
    }
  }

  public var edited: Bool {
    switch self {
    case let .published(post): post.edited
    case let .awaitingDetails(post): post.edited
    case .deleted: false
    }
  }
}

public struct CommunityPage: Sendable, Equatable {
  public let data: [CommunityPost]
  public let nextId: String?

  public init(data: [CommunityPost], nextId: String?) {
    self.data = data
    self.nextId = nextId
  }
}

public enum CommunityReply: Sendable, Equatable {
  case single(CommunityPost)
  case thread([CommunityPost])

  public var directPost: CommunityPost? {
    switch self {
    case let .single(post): post
    case let .thread(posts): posts.first
    }
  }
}

public struct CommunityReplyPage: Sendable, Equatable {
  public let data: [CommunityReply]
  public let nextId: String?

  public init(data: [CommunityReply], nextId: String?) {
    self.data = data
    self.nextId = nextId
  }
}

public struct CommunityPostDetails: Sendable, Equatable {
  public let post: CommunityPost
  public let upstream: [CommunityPost]
  public let replies: CommunityReplyPage

  public init(post: CommunityPost, upstream: [CommunityPost], replies: CommunityReplyPage) {
    self.post = post
    self.upstream = upstream
    self.replies = replies
  }
}

public enum CommunityError: Error, Equatable {
  case unauthorized
  case rejected(Int)
  case outcomeUnknown
  case unavailable
}
