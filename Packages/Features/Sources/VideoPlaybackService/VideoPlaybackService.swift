import AVFoundation
import Dependencies
import Foundation

package struct VideoPlaybackService: Sendable {
  package let play: @MainActor @Sendable (UUID, AVPlayer) -> Void
  package let stop: @MainActor @Sendable (UUID, AVPlayer) -> Void
  package let youtubeRequest: @Sendable (String) -> URLRequest?

  package init(
    play: @escaping @MainActor @Sendable (UUID, AVPlayer) -> Void,
    stop: @escaping @MainActor @Sendable (UUID, AVPlayer) -> Void,
    youtubeRequest: @escaping @Sendable (String) -> URLRequest?
  ) {
    self.play = play
    self.stop = stop
    self.youtubeRequest = youtubeRequest
  }
}

extension VideoPlaybackService: TestDependencyKey {
  package static let testValue = Self(
    play: { _, _ in reportIssue("Unexpected video playback") },
    stop: { _, player in player.pause() },
    youtubeRequest: { _ in nil }
  )
}
