import AudioPlaybackService
import CommunityMarkdownService
import Dependencies
import Foundation
import Observation

@MainActor @Observable
package final class MediaPlaybackModel {
  package private(set) var track: MarkdownMedia?
  package private(set) var activeVideo: UUID?
  @ObservationIgnored private var videoSession: (any VideoPlaybackSession)?
  @ObservationIgnored @Dependency(AudioPlaybackService.self) private var service
  @ObservationIgnored private lazy var player = service.makePlayer()

  var isLoading: Bool { player.isLoading }
  package var isPlaying: Bool { player.isPlaying }
  var isAdvancing: Bool { player.isAdvancing }
  var failed: Bool { player.failed }
  var position: Double { player.position }
  var duration: Double { player.duration }

  package func toggle(_ media: MarkdownMedia) {
    stopVideo()
    track = media
    player.toggle(media.url)
  }

  package func startVideo(_ id: UUID, session: (any VideoPlaybackSession)? = nil) {
    stopVideo()
    if track != nil { player.pause() }
    activeVideo = id
    videoSession = session
  }

  package func endVideo(_ id: UUID) {
    if activeVideo == id { stopVideo() }
  }

  func hostDisappeared() {
    // The host can disappear before AVKit announces PiP. The native
    // controller releases its session when it is actually dismantled.
    guard videoSession == nil else { return }
    stopVideo()
    stop()
  }

  func seek(to seconds: Double) { player.seek(to: seconds) }

  func stop() {
    if track != nil { player.stop() }
    track = nil
  }
}

private extension MediaPlaybackModel {
  private func stopVideo() {
    let previous = videoSession
    videoSession = nil
    activeVideo = nil
    previous?.stop()
  }
}

@MainActor package protocol VideoPlaybackSession: AnyObject {
  func stop()
}
