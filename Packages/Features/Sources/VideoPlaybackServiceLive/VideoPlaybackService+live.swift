import Dependencies
import VideoPlaybackService

extension VideoPlaybackService: DependencyKey {
  package static let liveValue: Self = {
    let live = VideoPlaybackServiceLive()
    return Self(
      play: { live.play($0, player: $1) },
      stop: { live.stop($0, player: $1) },
      youtubeRequest: { live.youtubeRequest($0) }
    )
  }()
}
