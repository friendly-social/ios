import AudioPlaybackService
import Dependencies

extension AudioPlaybackService: DependencyKey {
  public static let liveValue = Self(makePlayer: { AudioPlaybackServiceLive() })
}
