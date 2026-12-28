import CommunityService
import DependenciesMacros

@DependencyClient
public struct CommunityApi: Sendable {
  public var publish: @Sendable (
    _ post: CommunityPostSubmission,
    _ replyTo: CommunityReplyTarget?,
    _ credentials: CommunityCredentials
  ) async throws -> PostDescriptor
  public var edit: @Sendable (
    _ id: Int64,
    _ rich: CommunityRichText,
    _ credentials: CommunityCredentials
  ) async throws -> CommunityPost
  public var delete: @Sendable (Int64, CommunityCredentials) async throws -> Void
  public var list: @Sendable (String?, CommunityCredentials) async throws -> CommunityPage
  public var authorPosts: @Sendable (
    _ id: Int64,
    _ accessHash: String,
    _ cursor: String?,
    _ credentials: CommunityCredentials
  ) async throws -> CommunityPage
  public var details: @Sendable (PostDescriptor, CommunityCredentials) async throws -> CommunityPostDetails
  public var share: @Sendable (
    _ post: PostDescriptor,
    _ credentials: CommunityCredentials
  ) async throws -> Void
  public var unshare: @Sendable (
    _ post: PostDescriptor,
    _ credentials: CommunityCredentials
  ) async throws -> Void
  public var markRead: @Sendable (PostDescriptor, CommunityCredentials) async throws -> Void
  public var replies: @Sendable (PostDescriptor, String, CommunityCredentials) async throws -> CommunityReplyPage
}

public struct CommunityCredentials: Sendable, Equatable {
  public let accountID: Int64
  public let token: String

  public init(accountID: Int64, token: String) {
    self.accountID = accountID
    self.token = token
  }
}
