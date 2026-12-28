import UIKit

typealias EditorBlockAttachment = BlockAttachment & EditorBlockContent

@MainActor protocol EditorBlockContent: AnyObject {
  var markdown: String { get }
  var blockView: UIView { get }
  func height(for width: CGFloat) -> CGFloat
}

@MainActor class BlockAttachment: NSTextAttachment {
  override var usesTextAttachmentView: Bool { true }
  weak var model: CommunityEditorViewModel?

  func enableDrag(on view: UIView) {
    let drag = UIDragInteraction(delegate: self)
    drag.isEnabled = true
    view.addInteraction(drag)
  }

  override func viewProvider(
    for parentView: UIView?, location: any NSTextLocation,
    textContainer: NSTextContainer?
  ) -> NSTextAttachmentViewProvider? {
    let provider = EditorBlockProvider(
      textAttachment: self, parentView: parentView,
      textLayoutManager: textContainer?.textLayoutManager, location: location)
    provider.tracksTextAttachmentViewBounds = true
    return provider
  }
}

extension BlockAttachment: UIDragInteractionDelegate {
  func dragInteraction(
    _ interaction: UIDragInteraction, itemsForBeginning session: any UIDragSession
  ) -> [UIDragItem] {
    guard let block = self as? EditorBlockAttachment, model?.blockRange(block) != nil else {
      return []
    }
    let item = UIDragItem(itemProvider: NSItemProvider(object: block.markdown as NSString))
    item.localObject = self
    return [item]
  }

  func dragInteraction(
    _ interaction: UIDragInteraction,
    sessionIsRestrictedToDraggingApplication session: any UIDragSession
  ) -> Bool { true }

  func dragInteraction(
    _ interaction: UIDragInteraction, previewForLifting item: UIDragItem,
    session: any UIDragSession
  ) -> UITargetedDragPreview? {
    guard let box = (self as? EditorBlockAttachment)?.blockView, box.window != nil
    else { return nil }
    let parameters = UIDragPreviewParameters()
    parameters.backgroundColor = .secondarySystemGroupedBackground
    parameters.visiblePath = UIBezierPath(
      roundedRect: box.bounds, cornerRadius: box.layer.cornerRadius)
    return UITargetedDragPreview(view: box, parameters: parameters)
  }

  func dragInteraction(
    _ interaction: UIDragInteraction, sessionWillBegin session: any UIDragSession
  ) {
    UIImpactFeedbackGenerator(style: .light).impactOccurred()
  }
}

private final class EditorBlockProvider: NSTextAttachmentViewProvider {
  // TextKit's provider hooks are nonisolated. Keep UIKit access on the main thread.
  private func withBlock<Value: Sendable>(
    _ body: @MainActor (EditorBlockAttachment) -> Value
  ) -> Value? {
    guard Thread.isMainThread else { return nil }
    nonisolated(unsafe) let attachment = textAttachment as? EditorBlockAttachment
    return MainActor.assumeIsolated {
      guard let block = attachment else { return nil }
      return body(block)
    }
  }

  override func loadView() {
    view = withBlock { block in
      let view = block.blockView
      block.model?.registerBlockView(view)
      return view
    }
  }

  override func attachmentBounds(
    for attributes: [NSAttributedString.Key: Any], location: any NSTextLocation,
    textContainer: NSTextContainer?, proposedLineFragment: CGRect, position: CGPoint
  ) -> CGRect {
    let width = max(
      60, (textContainer?.size.width ?? 320) - 2 * (textContainer?.lineFragmentPadding ?? 0))
    let height = withBlock { $0.height(for: width) } ?? 90
    return CGRect(x: 0, y: -4, width: width, height: height)
  }
}
