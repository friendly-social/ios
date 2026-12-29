import CoreGraphics
import Dependencies
import DependenciesMacros
import Foundation

@DependencyClient
public struct VideoThumbnailService: Sendable {
  public var cachedThumbnail: @Sendable (_ url: URL) -> CGImage? = { _ in nil }
  public var cachedAspectRatio: @Sendable (_ url: URL) -> CGFloat? = { _ in nil }
  public var thumbnail: @Sendable (_ url: URL) async -> CGImage? = { _ in nil }
}

extension VideoThumbnailService: TestDependencyKey {
  public static let testValue = Self()
}
