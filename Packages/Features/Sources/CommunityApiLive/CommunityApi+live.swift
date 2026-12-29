import CommunityApi
import Dependencies

extension CommunityApi {
  public static func live() -> Self {
    let live = CommunityApiLive()
    return .init(
      publish: { post, target, credentials in
        try await live.publish(
          post.rich,
          isPrivate: post.isPrivate,
          replyTo: target,
          credentials: credentials
        )
      },
      edit: { try await live.edit(id: $0, text: $1, credentials: $2) },
      delete: { try await live.delete(id: $0, credentials: $1) },
      list: { try await live.list(cursor: $0, credentials: $1) },
      authorPosts: { id, hash, cursor, credentials in
        try await live.authorPosts(
          id: id,
          accessHash: hash,
          cursor: cursor,
          credentials: credentials
        )
      },
      details: { try await live.details($0, credentials: $1) },
      share: { try await live.share(post: $0, credentials: $1) },
      unshare: { try await live.unshare(post: $0, credentials: $1) },
      markRead: { try await live.markRead($0, credentials: $1) },
      replies: { try await live.replies(to: $0, cursor: $1, credentials: $2) }
    )
  }
}

extension CommunityApi: DependencyKey {
  public static var liveValue: Self { .live() }
}
