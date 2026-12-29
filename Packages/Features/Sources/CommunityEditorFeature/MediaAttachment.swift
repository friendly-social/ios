import AudioPlayerFeature
import CommunityMarkdownFeature
import CommunityMarkdownService
import SwiftUI
import UIKit

@MainActor final class MediaAttachment: BlockAttachment, EditorBlockContent {
  nonisolated private let source: String
  var upload: EditorMediaUpload?
  var markdown: String { upload?.published ?? source }
  nonisolated let media: MarkdownMedia
  private weak var renderedView: MediaBlockView?
  private var measuredSize = CGSize.zero

  nonisolated init(markdown: String, media: MarkdownMedia) {
    self.source = markdown
    self.media = media
    super.init(data: nil, ofType: nil)
    allowsTextAttachmentView = true
  }

  nonisolated convenience init?(markdown: String) {
    guard let document = try? MarkdownDocument(source: markdown),
      document.blocks.count == 1,
      case let .paragraph(inlines) = document.blocks.first?.kind,
      inlines.count == 1, case let .media(media) = inlines.first?.kind
    else { return nil }
    self.init(markdown: markdown, media: media)
  }

  required convenience init?(coder: NSCoder) {
    guard let source = coder.decodeObject(of: NSString.self, forKey: "markup") as String? else {
      return nil
    }
    self.init(markdown: source)
  }

  override func encode(with coder: NSCoder) {
    super.encode(with: coder)
    coder.encode(source, forKey: "markup")
  }

  var blockView: UIView {
    if let renderedView { return renderedView }
    let view = MediaBlockView(block: self, audio: model?.editorAudio)
    enableDrag(on: view)
    renderedView = view
    return view
  }

  func height(for width: CGFloat) -> CGFloat {
    let fallback = media.kind == .audio ? Constants.audioHeight : width / Constants.videoRatio
    let measured = abs(width - measuredSize.width) < 1
    return (measured ? measuredSize.height : fallback) + Constants.spacing
  }

  func measured(_ size: CGSize) {
    guard size.width > 0, size.height > 0, size != measuredSize else { return }
    measuredSize = size
    model?.resizeBlock(self)
  }
}

@MainActor private final class MediaBlockView: UIView {
  private let player: UIViewController

  init(block: MediaAttachment, audio: MediaPlaybackModel?) {
    let content = EditorMediaView(media: block.media, upload: block.upload)
      .environment(\.markdownAudio, audio)
      .fixedSize(horizontal: false, vertical: true)
      .onGeometryChange(for: CGSize.self) { proxy in
        CGSize(width: proxy.size.width, height: ceil(proxy.size.height))
      } action: { [weak block] size in
        block?.measured(size)
      }
      .frame(maxHeight: .infinity, alignment: .top)
    let host = UIHostingController(rootView: content)
    host.safeAreaRegions = []
    host.view.backgroundColor = .clear
    player = host
    super.init(frame: .zero)
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    let parent = window == nil ? nil : sequence(first: self as UIResponder, next: { $0.next })
      .lazy.compactMap { $0 as? UIViewController }.first
    guard player.parent !== parent else { return }
    if player.parent != nil {
      player.willMove(toParent: nil)
      player.view.removeFromSuperview()
      player.removeFromParent()
    }
    guard let parent else { return }
    parent.addChild(player)
    addSubview(player.view)
    player.didMove(toParent: parent)
    setNeedsLayout()
  }

  required init?(coder: NSCoder) { nil }

  override func layoutSubviews() {
    super.layoutSubviews()
    player.view.frame = bounds.divided(atDistance: Constants.spacing, from: .maxYEdge).remainder
  }
}

private enum Constants {
  static let audioHeight: CGFloat = 50
  static let videoRatio: CGFloat = 16 / 9
  static let spacing: CGFloat = 8
}
