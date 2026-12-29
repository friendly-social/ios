import Dependencies
import Foundation

public struct AudioPlaybackService: Sendable {
  public var makePlayer: @MainActor @Sendable () -> any AudioPlayback

  public init(makePlayer: @escaping @MainActor @Sendable () -> any AudioPlayback) {
    self.makePlayer = makePlayer
  }
}

@MainActor public protocol AudioPlayback: AnyObject, Observable {
  var isLoading: Bool { get }
  var isPlaying: Bool { get }
  var isAdvancing: Bool { get }
  var failed: Bool { get }
  var position: Double { get }
  var duration: Double { get }

  func toggle(_ url: URL)
  func pause()
  func stop()
  func seek(to seconds: Double)
}

public extension AudioPlayback {
  var isLoading: Bool { false }
}

extension AudioPlaybackService: TestDependencyKey {
  public static let testValue = Self(makePlayer: { TestPlayer() })
}

@MainActor private final class TestPlayer: AudioPlayback {
  let isPlaying = false
  let isAdvancing = false
  let failed = false
  let position = 0.0
  let duration = 0.0

  func toggle(_ url: URL) { reportIssue("Unexpected audio playback") }
  func pause() {}
  func stop() {}
  func seek(to seconds: Double) {}
}
