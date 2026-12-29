import AudioPlayerFeature
import CommunityMarkdownService
import Dependencies
import SwiftUI
import VideoPlaybackService
import WebKit

struct YoutubeEmbedView: UIViewRepresentable {
  let session: YoutubeVideoSession
  @Environment(\.openURL) private var openURL

  func makeCoordinator() -> Coordinator { session.coordinator }

  func makeUIView(context: Context) -> WKWebView {
    session.webView
  }

  func updateUIView(_ view: WKWebView, context: Context) {
    context.coordinator.openURL = openURL
  }

  static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
    coordinator.session?.detach()
  }
}

extension YoutubeEmbedView {
  @MainActor
  final class Coordinator: NSObject, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler {
    var openURL: OpenURLAction
    weak var session: YoutubeVideoSession?

    init(openURL: OpenURLAction) { self.openURL = openURL }

    func userContentController(
      _ userContentController: WKUserContentController, didReceive message: WKScriptMessage
    ) {
      guard let active = message.body as? Bool else { return }
      session?.setPresentedOutsidePost(active)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
      session?.setPresentedOutsidePost(false)
    }

    func webView(
      _ webView: WKWebView,
      createWebViewWith configuration: WKWebViewConfiguration,
      for navigationAction: WKNavigationAction,
      windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
      if let url = navigationAction.request.url, Self.isVideoLink(url) {
        openURL(url)
      }
      return nil
    }

    func webView(
      _ webView: WKWebView,
      decidePolicyFor navigationAction: WKNavigationAction
    ) async -> WKNavigationActionPolicy {
      guard navigationAction.targetFrame?.isMainFrame == true,
            let url = navigationAction.request.url, Self.isVideoLink(url) else { return .allow }
      openURL(url)
      return .cancel
    }

    static func isVideoLink(_ url: URL) -> Bool {
      !url.path.hasPrefix("/embed/") && MarkdownMedia.youtubeID(url) != nil
    }
  }
}

@MainActor final class YoutubeVideoSession: VideoPlaybackSession {
  let webView: WKWebView
  let coordinator = YoutubeEmbedView.Coordinator(openURL: OpenURLAction { _ in .systemAction })
  @Dependency(VideoPlaybackService.self) private var playback
  private let id: UUID
  private weak var owner: MediaPlaybackModel?
  private var attached = true
  private var presentedOutsidePost = false

  init(id: UUID, owner: MediaPlaybackModel?) {
    self.id = id
    self.owner = owner
    let configuration = WKWebViewConfiguration()
    configuration.allowsInlineMediaPlayback = true
    configuration.allowsPictureInPictureMediaPlayback = true
    let content = configuration.userContentController
    content.add(coordinator, contentWorld: .defaultClient, name: Constants.handler)
    content.addUserScript(WKUserScript(
      source: Constants.presentationScript,
      injectionTime: .atDocumentStart,
      forMainFrameOnly: true,
      in: .defaultClient
    ))
    webView = WKWebView(frame: .zero, configuration: configuration)
    coordinator.session = self
    webView.uiDelegate = coordinator
    webView.navigationDelegate = coordinator
  }

  func play(_ youtubeID: String) {
    guard let request = playback.youtubeRequest(youtubeID) else { return }
    owner?.startVideo(id, session: self)
    webView.load(request)
  }

  func stop() {
    coordinator.session = nil
    webView.stopLoading()
    webView.pauseAllMediaPlayback(completionHandler: nil)
    webView.closeAllMediaPresentations(completionHandler: nil)
  }
}

private extension YoutubeVideoSession {
  func detach() {
    attached = false
    finishIfDetached()
  }

  func setPresentedOutsidePost(_ active: Bool) {
    presentedOutsidePost = active
    finishIfDetached()
  }

  private func finishIfDetached() {
    guard !attached, !presentedOutsidePost else { return }
    if let owner { owner.endVideo(id) } else { stop() }
  }
}

private enum Constants {
  static let handler = "videoPresentation"
  static let presentationScript = """
    let activeVideo = null;
    function update(video, active) {
      if (!(video instanceof HTMLVideoElement)) return;
      if (!active && activeVideo !== video) return;
      activeVideo = active ? video : null;
      window.webkit.messageHandlers.\(handler).postMessage(active);
    }
    function syncPresentation(event) {
      const video = event.target;
      const mode = video.webkitPresentationMode;
      update(video, mode === 'picture-in-picture' || mode === 'fullscreen');
    }
    document.addEventListener('enterpictureinpicture', e => update(e.target, true), true);
    // WebKit can leave PiP directly into its fullscreen player.
    document.addEventListener('leavepictureinpicture', syncPresentation, true);
    document.addEventListener('webkitpresentationmodechanged', syncPresentation, true);
    """
}
