import Dependencies
import Foundation

package struct MediaSessionService: Sendable {
  package enum Kind: Sendable { case audio, video }

  package let activate: @MainActor @Sendable (UUID, Kind) throws -> Void
  package let release: @MainActor @Sendable (UUID) -> Void

  package init(
    activate: @escaping @MainActor @Sendable (UUID, Kind) throws -> Void,
    release: @escaping @MainActor @Sendable (UUID) -> Void
  ) {
    self.activate = activate
    self.release = release
  }
}

extension MediaSessionService: TestDependencyKey {
  package static let testValue = Self(activate: { _, _ in }, release: { _ in })
}
