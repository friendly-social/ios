import Dependencies
import MediaFileService

extension MediaFileService: DependencyKey {
  package static let liveValue: Self = {
    let cache = MediaFileCache()
    return Self(
      cachedURL: { await cache.cachedURL($0, kind: $1) },
      localURL: { try await cache.localURL($0, kind: $1) },
      remember: { try await cache.remember($0, remote: $1, kind: $2) }
    )
  }()
}
