import AVFoundation
import AudioPlaybackService
import Combine
import Dependencies
import Foundation
import MediaFileService
import MediaSessionService
import Observation

@MainActor @Observable
final class AudioPlaybackServiceLive: AudioPlayback {
  @ObservationIgnored @Dependency(MediaSessionService.self) private var session
  @ObservationIgnored @Dependency(MediaFileService.self) private var cache
  @ObservationIgnored private var download: Task<Void, Never>?
  private(set) var isLoading = false
  private let sessionID = UUID()
  private var url: URL?
  private var sampledPosition: Double = 0
  private var sampleTime = ContinuousClock.Instant.now
  private var speed: Double = 0
  var isAdvancing: Bool { speed > 0 }

  var position: Double {
    guard isAdvancing else { return sampledPosition }
    let elapsed = sampleTime.duration(to: .now) / .seconds(1)
    return min(duration, sampledPosition + elapsed * speed)
  }

  private(set) var duration: Double = 0
  private(set) var isPlaying = false
  private(set) var failed = false
  @ObservationIgnored private var player: AVPlayer?
  @ObservationIgnored private var observations: [NSKeyValueObservation] = []
  @ObservationIgnored private var endObservation: AnyCancellable?
  private var reachedEnd = false
  @ObservationIgnored private var clock: Any?

  func toggle(_ url: URL) {
    if isLoading && self.url == url {
      stop()
      return
    }
    if url != self.url || failed || player == nil {
      stop()
      self.url = url
      if MediaFileService.isHosted(url) {
        load(url)
        return
      }
      prepare(url)
    }
    guard let player else { return }
    if player.timeControlStatus != .paused {
      pause()
    } else {
      if reachedEnd || (duration > 0 && position >= duration) { seek(to: 0) }
      do {
        try session.activate(sessionID, .audio)
        player.play()
      } catch { failed = true }
    }
  }

  func pause() {
    if isLoading { stop(); return }
    guard let player else { return }
    player.pause()
    refresh(player)
  }

  func stop() {
    download?.cancel()
    download = nil
    isLoading = false
    url = nil
    failed = false
    guard let player else { return }
    observations.removeAll()
    endObservation = nil
    reachedEnd = false
    if let clock { player.removeTimeObserver(clock) }
    clock = nil
    player.pause()
    player.replaceCurrentItem(with: nil)
    self.player = nil
    isPlaying = false
    speed = 0
    sampledPosition = 0
    duration = 0
    session.release(sessionID)
  }

  func seek(to seconds: Double) {
    guard duration > 0, seconds.isFinite else { return }
    speed = 0
    reachedEnd = false
    sampledPosition = min(duration, max(0, seconds))
    let time = CMTime(seconds: sampledPosition, preferredTimescale: Constants.timescale)
    player?.seek(to: time) { [weak self, weak player] finished in
      Task { @MainActor in
        guard finished, let self, let player, self.player === player else { return }
        self.refresh(player)
      }
    }
  }
}

private extension AudioPlaybackServiceLive {
  private func load(_ remote: URL) {
    isLoading = true
    let cache = cache
    download = Task { [weak self] in
      do {
        let file = try await cache.localURL(remote: remote, kind: .audio)
        guard !Task.isCancelled, let self, url == remote else { return }
        isLoading = false
        prepare(file)
        toggle(remote)
      } catch {
        guard !Task.isCancelled, let self, url == remote else { return }
        isLoading = false
        failed = true
      }
    }
  }

  private func prepare(_ file: URL) {
    let player = AVPlayer(url: file)
    self.player = player
    observe(player)
  }

  private func observe(_ player: AVPlayer) {
    guard let item = player.currentItem else { return }
    let update: @Sendable () -> Void = { [weak self, weak player] in
      Task { @MainActor in
        guard let self, let player, self.player === player else { return }
        self.refresh(player)
      }
    }
    observations = [
      player.observe(\.timeControlStatus, options: [.new]) { _, _ in update() },
      item.observe(\.status, options: [.initial, .new]) { _, _ in update() },
      item.observe(\.duration, options: [.new]) { _, _ in update() },
    ]
    endObservation = NotificationCenter.default.publisher(
      for: AVPlayerItem.didPlayToEndTimeNotification, object: item
    )
      .sink { [weak self, weak player] _ in
        Task { @MainActor in
        guard let self, let player, self.player === player, player.timeControlStatus == .paused
        else { return }
          self.reachedEnd = true
          self.refresh(player)
        }
      }
    clock = player.addPeriodicTimeObserver(forInterval: Constants.tick, queue: .main) { _ in
      update()
    }
  }

  private func refresh(_ player: AVPlayer) {
    let seconds = player.currentTime().seconds
    let length = player.currentItem?.duration.seconds ?? 0
    duration = length.isFinite ? max(0, length) : 0
    sampledPosition = reachedEnd ? duration : (seconds.isFinite ? max(0, seconds) : 0)
    sampleTime = .now
    if player.currentItem?.status == .failed { failed = true }
    isPlaying = !failed && player.timeControlStatus != .paused
    speed = !failed && player.timeControlStatus == .playing ? Double(player.rate) : 0
  }
}

private enum Constants {
  static let timescale: CMTimeScale = 600
  static let tick = CMTime(value: 1, timescale: 2)
}
