import AccountStorageService
import CommunityApi
import CommunityService
import Dependencies
import Models

struct CommunityServiceLive: Sendable {
  @Dependency(AccountStorageService.self) private var storage
  @Dependency(CommunityApi.self) private var api

  func publish(_ post: CommunityPostSubmission) async throws -> PostDescriptor {
    try await perform { try await api.publish(post: post, replyTo: nil, credentials: $0) }
  }

  func list(_ cursor: String?) async throws -> CommunityPage {
    try await perform { try await api.list(cursor, $0) }
  }

  func authorPosts(_ profile: ProfileSelection, cursor: String?) async throws -> CommunityPage {
    try await authorized { authorization, credentials in
      let (id, hash) = profile.identity(for: authorization)
      return try await api.authorPosts(
        id: id.int64,
        accessHash: hash.string,
        cursor: cursor,
        credentials: credentials
      )
    }
  }

  func edit(_ id: Int64, _ rich: CommunityRichText) async throws -> CommunityPost {
    try await perform { try await api.edit(id: id, rich: rich, credentials: $0) }
  }

  func delete(_ id: Int64) async throws {
    try await perform { try await api.delete(id, $0) }
  }

  func reply(
    _ parent: CommunityReplyTarget,
    _ rich: CommunityRichText
  ) async throws -> PostDescriptor {
    let post = CommunityPostSubmission(rich: rich)
    return try await perform { try await api.publish(post: post, replyTo: parent, credentials: $0) }
  }

  func details(_ descriptor: PostDescriptor) async throws -> CommunityPostDetails {
    try await perform { try await api.details(descriptor, $0) }
  }

  func share(_ post: PostDescriptor, shared: Bool) async throws {
    try await perform { credentials in
      if shared { try await api.share(post: post, credentials: credentials) }
      else { try await api.unshare(post: post, credentials: credentials) }
    }
  }

  func markRead(_ descriptor: PostDescriptor) async throws {
    try await perform { try await api.markRead(descriptor, $0) }
  }

  func replies(_ descriptor: PostDescriptor, _ cursor: String) async throws -> CommunityReplyPage {
    try await perform { try await api.replies(descriptor, cursor, $0) }
  }
}

private extension CommunityServiceLive {
  private func perform<Value: Sendable>(
    _ operation: @Sendable (CommunityCredentials) async throws -> Value
  ) async throws -> Value {
    try await authorized { _, credentials in try await operation(credentials) }
  }

  private func authorized<Value: Sendable>(
    _ operation: @Sendable (Authorization, CommunityCredentials) async throws -> Value
  ) async throws -> Value {
    guard let authorization = try? storage.loadAuthorization() else {
      throw CommunityError.unauthorized
    }
    let credentials = CommunityCredentials(
      accountID: authorization.id.int64, token: authorization.token.string)
    let value = try await operation(authorization, credentials)
    guard let current = try? storage.loadAuthorization(),
          current.id == authorization.id,
          current.token == authorization.token else {
      throw CommunityError.unauthorized
    }
    return value
  }
}
