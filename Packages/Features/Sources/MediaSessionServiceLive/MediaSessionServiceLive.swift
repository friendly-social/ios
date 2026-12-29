import AVFoundation
import Foundation
import MediaSessionService
import OSLog

@MainActor final class MediaSessionServiceLive {
  private var owner: UUID?
  private let logger = Logger(subsystem: "Friendly", category: "MediaSession")

  nonisolated init() {}

  func activate(_ id: UUID, kind: MediaSessionService.Kind) throws {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.setCategory(.playback, mode: kind == .video ? .moviePlayback : .default)
      try session.setActive(true)
      owner = id
    } catch {
      logger.error("Audio session activation failed: \(error.localizedDescription)")
      throw error
    }
  }

  func release(_ id: UUID) {
    // A paused track can be closed after another player has acquired the session.
    guard owner == id else { return }
    owner = nil
    do {
      try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    } catch {
      logger.error("Audio session deactivation failed: \(error.localizedDescription)")
    }
  }
}
