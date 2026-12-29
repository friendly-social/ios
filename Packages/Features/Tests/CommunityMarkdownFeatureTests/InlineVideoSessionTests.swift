@testable import AudioPlayerFeature
import AVKit
@testable import CommunityMarkdownFeature
import Foundation
import Testing
import UIKit
@testable import VideoPlayerFeature
import WebKit

@MainActor struct InlineVideoSessionTests {
  @Test(arguments: [true, false])
  func youtubeSurvivesPostRemovalOnlyWhileInPictureInPicture(webkit: Bool) async throws {
    let owner = MediaPlaybackModel()
    let id = UUID()
    let session = YoutubeVideoSession(id: id, owner: owner)
    owner.startVideo(id, session: session)
    try await loadVideo(session)
    try await changePresentation(session, to: "picture-in-picture", webkit: webkit)
    YoutubeEmbedView.dismantleUIView(session.webView, coordinator: session.coordinator)
    owner.hostDisappeared()
    #expect(owner.activeVideo == id)
    try await changePresentation(session, to: "inline", webkit: webkit)
    #expect(owner.activeVideo == nil)
  }

  @Test(arguments: [true, false])
  func youtubeReturnsToFullscreenAfterPostRemoval(webkit: Bool) async throws {
    let owner = MediaPlaybackModel()
    let id = UUID()
    let session = YoutubeVideoSession(id: id, owner: owner)
    owner.startVideo(id, session: session)
    try await loadVideo(session)
    try await changePresentation(session, to: "picture-in-picture", webkit: webkit)
    YoutubeEmbedView.dismantleUIView(session.webView, coordinator: session.coordinator)
    try await changePresentation(session, to: "fullscreen", webkit: webkit)
    #expect(owner.activeVideo == id)
    #expect(session.coordinator.session === session)
    try await changePresentation(session, to: "picture-in-picture", webkit: webkit)
    #expect(owner.activeVideo == id)
    try await changePresentation(session, to: "fullscreen", webkit: webkit)
    try await changePresentation(session, to: "inline", webkit: true)
    #expect(owner.activeVideo == nil)
  }

  @Test func youtubeStopsWhenLeavingPostWithoutPictureInPicture() {
    let owner = MediaPlaybackModel()
    let id = UUID()
    let session = YoutubeVideoSession(id: id, owner: owner)
    owner.startVideo(id, session: session)
    YoutubeEmbedView.dismantleUIView(session.webView, coordinator: session.coordinator)
    #expect(owner.activeVideo == nil)
  }

  @Test func nativePlayerSupportsAutomaticPictureInPicture() {
    let owner = MediaPlaybackModel()
    let session = makeSession(owner)
    #expect(session.controller.allowsPictureInPicturePlayback)
    #expect(session.controller.canStartPictureInPictureAutomaticallyFromInline)
    session.detach()
  }

  @Test func hostDisappearanceBeforePictureInPictureDoesNotStopVideo() {
    let owner = MediaPlaybackModel()
    let session = makeSession(owner)
    owner.hostDisappeared()
    #expect(session.controller.player?.currentItem === session.item)
    session.playerViewControllerWillStartPictureInPicture(session.controller)
    session.detach()
    #expect(session.controller.player?.currentItem === session.item)
    session.playerViewControllerDidStopPictureInPicture(session.controller)
    #expect(session.controller.player == nil)
  }

  @Test func removingThePostKeepsPictureInPictureAliveUntilStopped() throws {
    let owner = MediaPlaybackModel()
    weak var retained: InlineVideoSession?
    do {
      let session = makeSession(owner)
      retained = session
      session.playerViewControllerWillStartPictureInPicture(session.controller)
      session.detach()
      owner.hostDisappeared()
    }
    let session = try #require(retained)
    #expect(session.controller.player?.currentItem === session.item)
    session.playerViewControllerDidStopPictureInPicture(session.controller)
    #expect(owner.activeVideo == nil)
    #expect(session.controller.player == nil)
  }

  @Test func restorationAfterLeavingPostUsesTheSamePlayer() async throws {
    let owner = MediaPlaybackModel()
    let session = makeSession(owner)
    let scene = try #require(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let previous = scene.keyWindow
    let window = UIWindow(windowScene: scene)
    let host = UIViewController()
    window.rootViewController = host
    window.makeKeyAndVisible()
    defer {
      window.isHidden = true
      previous?.makeKey()
    }
    let player = try #require(session.controller.player)
    host.addChild(session.controller)
    host.view.addSubview(session.controller.view)
    session.controller.didMove(toParent: host)
    session.playerViewControllerWillStartPictureInPicture(session.controller)
    session.controller.willMove(toParent: nil)
    session.controller.view.removeFromSuperview()
    session.controller.removeFromParent()
    session.detach()
    let restored = await restore(session)
    session.playerViewControllerDidStopPictureInPicture(session.controller)
    #expect(restored)
    #expect(host.presentedViewController === session.controller)
    #expect(session.controller.player === player)
    #expect(session.isFullScreen)
    owner.endVideo(try #require(owner.activeVideo))
  }

  @Test func inlinePlaybackStopsWhenLeavingThePost() {
    let owner = MediaPlaybackModel()
    let session = makeSession(owner)
    session.detach()
    #expect(owner.activeVideo == nil)
    #expect(session.controller.player == nil)
  }

  @Test func replacingVideoStopsDetachedPlayerAndIgnoresLateCallbacks() {
    let owner = MediaPlaybackModel()
    let previous = makeSession(owner)
    previous.playerViewControllerWillStartPictureInPicture(previous.controller)
    previous.detach()
    let current = makeSession(owner)
    previous.playerViewControllerDidStopPictureInPicture(previous.controller)
    #expect(previous.controller.player == nil)
    #expect(current.controller.player?.currentItem === current.item)
    current.detach()
  }

  @Test func failedPictureInPictureReleasesDetachedPlayer() {
    let owner = MediaPlaybackModel()
    let session = makeSession(owner)
    session.playerViewControllerWillStartPictureInPicture(session.controller)
    session.detach()
    session.playerViewController(
      session.controller, failedToStartPictureInPictureWithError: CancellationError())
    #expect(owner.activeVideo == nil)
    #expect(session.controller.player == nil)
  }
}

private extension InlineVideoSessionTests {
  private func loadVideo(_ session: YoutubeVideoSession) async throws {
    session.webView.loadHTMLString("<video></video>", baseURL: nil)
    let deadline = ContinuousClock.now + .seconds(10)
    while ContinuousClock.now < deadline {
      let ready = try await session.webView.callAsyncJavaScript(
        "return document.readyState === 'complete' && !!document.querySelector('video')",
        arguments: [:], in: nil, contentWorld: .defaultClient)
      if ready as? Bool == true { return }
      try await Task.sleep(for: .milliseconds(50))
    }
    throw URLError(.timedOut)
  }

  private func changePresentation(_ session: YoutubeVideoSession, to mode: String, webkit: Bool)
    async throws
  {
    _ = try await session.webView.callAsyncJavaScript(
      """
      const video = document.querySelector("video");
      Object.defineProperty(video, "webkitPresentationMode", {value: mode, configurable: true});
      const event = mode === "picture-in-picture"
        ? "enterpictureinpicture" : "leavepictureinpicture";
      video.dispatchEvent(new Event(webkit ? "webkitpresentationmodechanged" : event));
      """,
      arguments: ["mode": mode, "webkit": webkit],
      in: nil,
      contentWorld: .defaultClient
    )
  }

  private func restore(_ session: InlineVideoSession) async -> Bool {
    await withCheckedContinuation { continuation in
      session.playerViewController(
        session.controller,
        restoreUserInterfaceForPictureInPictureStopWithCompletionHandler: {
        continuation.resume(returning: $0)
      })
    }
  }

  private func makeSession(_ owner: MediaPlaybackModel) -> InlineVideoSession {
    let id = UUID()
    let url = URL(fileURLWithPath: "/unused.mp4")
    let session = InlineVideoSession(url: url, id: id, owner: owner)
    owner.startVideo(id, session: session)
    return session
  }
}
