import CommunityService
import Dependencies

extension CommunityService {
  public static func live() -> Self {
    let live = CommunityServiceLive()
    return .init(
      publish: { try await live.publish($0) },
      list: { try await live.list($0) },
      authorPosts: { try await live.authorPosts($0, cursor: $1) },
      edit: { try await live.edit($0, $1) },
      delete: { try await live.delete($0) },
      reply: { try await live.reply($0, $1) },
      details: { try await live.details($0) },
      share: { try await live.share($0, shared: true) },
      unshare: { try await live.share($0, shared: false) },
      markRead: { try await live.markRead($0) },
      replies: { try await live.replies($0, $1) }
    )
  }
}

extension CommunityService: DependencyKey {
  public static var liveValue: Self { .live() }
}
