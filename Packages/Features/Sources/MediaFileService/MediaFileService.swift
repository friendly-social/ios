import Dependencies
import DependenciesMacros
import Foundation

package enum MediaFileKind: Sendable {
  case video
  case audio
}

@DependencyClient
package struct MediaFileService: Sendable {
  package var cachedURL: @Sendable (
    _ remote: URL,
    _ kind: MediaFileKind
  ) async -> URL? = { _, _ in nil }
  package var localURL: @Sendable (
    _ remote: URL,
    _ kind: MediaFileKind
  ) async throws -> URL
  package var remember: @Sendable (
    _ file: URL,
    _ remote: URL,
    _ kind: MediaFileKind
  ) async throws -> Void
}

extension MediaFileService: TestDependencyKey {
  package static let testValue = Self()
}

package extension MediaFileService {
  static func isHosted(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == "https", url.host?.lowercased() == "api.getfriend.ly",
      url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return false }
    let parts = url.path.split(separator: "/")
    return parts.count == 4 && parts[0] == "files" && parts[1] == "download"
      && Int64(parts[2]) != nil && !parts[3].isEmpty
  }
}
