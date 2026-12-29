import AVKit
import AudioPlayerFeature
import Dependencies
import Foundation
import VideoPlaybackService

@MainActor final class InlineVideoSession: NSObject, VideoPlaybackSession {
  let controller = AVPlayerViewController()
  let item: AVPlayerItem
  @Dependency(VideoPlaybackService.self) private var playback
  private let id: UUID
  private weak var owner: MediaPlaybackModel?
  private weak var scene: UIWindowScene?
  private var attached = true
  private var pictureInPicture = false
  private var presentation = Presentation.inline

  private enum Presentation {
    case inline, fullScreen, restored
  }

  var isFullScreen: Bool { presentation != .inline }

  init(url: URL, id: UUID, owner: MediaPlaybackModel?) {
    self.id = id
    self.owner = owner
    item = AVPlayerItem(url: url)
    super.init()
    controller.player = AVPlayer(playerItem: item)
    controller.delegate = self
    controller.allowsPictureInPicturePlayback = true
    controller.canStartPictureInPictureAutomaticallyFromInline = true
  }

  func play() {
    owner?.startVideo(id, session: self)
    if let player = controller.player { playback.play(id, player) }
  }

  func attach() -> AVPlayerViewController {
    attached = true
    rememberScene()
    return controller
  }

  func detach() {
    attached = false
    finishIfDetached()
  }

  func stop() {
    if presentation == .restored { controller.dismiss(animated: true) }
    controller.delegate = nil
    if let player = controller.player { playback.stop(id, player) }
    controller.player = nil
  }
}

extension InlineVideoSession: @preconcurrency AVPlayerViewControllerDelegate {
  func playerViewControllerWillStartPictureInPicture(
    _ playerViewController: AVPlayerViewController
  ) {
    rememberScene()
    pictureInPicture = true
  }

  func playerViewController(
    _ playerViewController: AVPlayerViewController,
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion:
      @escaping (Bool) -> Void
  ) {
    if attached || presentation == .restored {
      completion(true)
      return
    }
    guard let presenter, controller.parent == nil, controller.presentingViewController == nil,
          controller.player != nil else {
      completion(false)
      return
    }
    presentation = .restored
    controller.modalPresentationStyle = .fullScreen
    presenter.present(controller, animated: true) { [weak self] in
      let restored = self?.controller.presentingViewController != nil
      if !restored { self?.presentation = .inline }
      completion(restored)
    }
  }

  func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {
    pictureInPicture = false
    finishIfDetached()
  }

  func playerViewController(
    _ playerViewController: AVPlayerViewController,
    failedToStartPictureInPictureWithError error: any Error
  ) {
    pictureInPicture = false
    finishIfDetached()
  }

  func playerViewController(
    _ playerViewController: AVPlayerViewController,
    willBeginFullScreenPresentationWithAnimationCoordinator coordinator:
      UIViewControllerTransitionCoordinator
  ) {
    rememberScene()
    presentation = .fullScreen
    coordinator.animate(alongsideTransition: nil) { [weak self] context in
      if context.isCancelled {
        self?.presentation = .inline
        self?.finishIfDetached()
      }
    }
  }

  func playerViewController(
    _ playerViewController: AVPlayerViewController,
    willEndFullScreenPresentationWithAnimationCoordinator coordinator:
      UIViewControllerTransitionCoordinator
  ) {
    let wasPlaying = playerViewController.player?.timeControlStatus == .playing
    coordinator.animate(alongsideTransition: nil) { [weak self] context in
      guard let self, !context.isCancelled else { return }
      presentation = .inline
      if attached && wasPlaying { controller.player?.play() }
      finishIfDetached()
    }
  }
}

private extension InlineVideoSession {
  private func rememberScene() {
    if let current = controller.viewIfLoaded?.window?.windowScene { scene = current }
  }

  private var presenter: UIViewController? {
    guard var top = scene?.keyWindow?.rootViewController else { return nil }
    while let next = top.presentedViewController { top = next }
    guard !top.isBeingDismissed, top.viewIfLoaded?.window != nil else { return nil }
    return top
  }

  private func finishIfDetached() {
    guard !attached, !pictureInPicture, !isFullScreen, controller.player != nil else { return }
    if let owner { owner.endVideo(id) } else { stop() }
  }
}
