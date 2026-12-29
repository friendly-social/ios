import AVFoundation
import Dependencies
import Foundation
import MediaSessionService
import OSLog

struct VideoPlaybackServiceLive: Sendable {
  @Dependency(MediaSessionService.self) private var session

  @MainActor func play(_ id: UUID, player: AVPlayer) {
    do {
      try session.activate(id, .video)
    } catch {
      Logger(subsystem: "Friendly", category: "Video").notice("Deferring audio activation to AVKit")
    }
    player.play()
  }

  @MainActor func stop(_ id: UUID, player: AVPlayer) {
    player.pause()
    session.release(id)
  }

  func youtubeRequest(_ id: String) -> URLRequest? {
    guard id.wholeMatch(of: /[a-zA-Z0-9_-]{11}/) != nil,
          let url = URL(string: "https://www.youtube.com/embed/\(id)?playsinline=1&autoplay=1")
    else { return nil }
    var request = URLRequest(url: url)
    if let bundle = Bundle.main.bundleIdentifier {
      request.setValue("https://\(bundle.lowercased())", forHTTPHeaderField: "Referer")
    }
    return request
  }
}
