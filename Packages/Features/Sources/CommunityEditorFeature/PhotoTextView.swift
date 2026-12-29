import AudioPlayerFeature
import CommunityMarkdownFeature
import SwiftUI
import UIKit

struct PhotoTextView: UIViewRepresentable {
  @Environment(\.markdownAudio) private var audio
  let model: CommunityEditorViewModel
  let autofocus: Bool
  var maximumHeight: CGFloat?
  var isActive = true
  var compact = false
  var suggestionHeight: CGFloat = 0
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  func makeUIView(context: Context) -> PhotoTextArea {
    let view = PhotoTextArea(frame: .zero, textContainer: nil)
    context.coordinator.dynamicTypeSize = dynamicTypeSize
    view.autofocus = autofocus
    view.font = .preferredFont(forTextStyle: .body)
    let borderless = compact || maximumHeight != nil
    view.backgroundColor = borderless ? .clear : .systemBackground
    view.adjustsFontForContentSizeCategory = true
    view.textContainerInset = borderless ? .zero : Constants.editorInsets
    if borderless { view.textContainer.lineFragmentPadding = 0 }
    view.delegate = context.coordinator
    if !compact {
      view.textDragDelegate = context.coordinator
      view.textDropDelegate = context.coordinator
    }
    view.allowsEditingTextAttributes = !compact
    view.accessibilityIdentifier = "community.richEditor"
    view.accessibilityLabel = String(localized: .editorAccessibilityLabel)
    view.audio = audio
    if isActive { model.attach(view) }
    view.photoClipboard.compact = compact
    return view
  }

  func updateUIView(_ uiView: PhotoTextArea, context: Context) {
    uiView.isUserInteractionEnabled = isActive
    if isActive { model.attach(uiView) }
    if !compact { uiView.reserveSpaceBelowCaret(forSuggestions: suggestionHeight) }
    guard context.coordinator.dynamicTypeSize != dynamicTypeSize else { return }
    context.coordinator.dynamicTypeSize = dynamicTypeSize
    model.updateFonts()
  }

  func sizeThatFits(
    _ proposal: ProposedViewSize,
    uiView: PhotoTextArea,
    context: Context
  ) -> CGSize? {
    guard compact || maximumHeight != nil, let width = proposal.width,
      width.isFinite, width > 0 else { return nil }
    let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
    let lineHeight = UIFont.preferredFont(forTextStyle: .body).lineHeight
    let height = min(fitting.height, maximumHeight ?? ceil(lineHeight * Constants.replyLines))
    return CGSize(width: width, height: height)
  }

  func makeCoordinator() -> Coordinator { Coordinator(model) }

  static func dismantleUIView(_ uiView: PhotoTextArea, coordinator: Coordinator) {
    uiView.textDragDelegate = nil
    uiView.textDropDelegate = nil
    uiView.delegate = nil
    uiView.pasteDelegate = nil
    coordinator.model.detach(from: uiView)
  }

  final class Coordinator: NSObject, UITextViewDelegate {
    let model: CommunityEditorViewModel
    var dynamicTypeSize: DynamicTypeSize?

    init(_ model: CommunityEditorViewModel) { self.model = model }

    func textViewDidBeginEditing(_ textView: UITextView) {
      model.isTextFocused = true
      model.updateVisibleCaret(in: textView)
    }

    func textViewDidEndEditing(_ textView: UITextView) { model.isTextFocused = false }

    func textViewDidChange(_ textView: UITextView) {
      model.refresh()
      textView.invalidateIntrinsicContentSize()
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
      model.selectionChanged()
      model.updateVisibleCaret(in: textView)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
      if let view = scrollView as? UITextView { model.updateVisibleCaret(in: view) }
    }

    func textView(
      _ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction
    ) -> UIAction? {
      guard case let .link(url) = textItem.content else { return defaultAction }
      let range = textItem.range
      return UIAction(title: String(localized: .editorLink)) { [weak model] _ in
        model?.beginLinkEditing(in: range, url: url)
      }
    }
  }
}

final class PhotoTextArea: UITextView {
  weak var audio: MediaPlaybackModel?
  var autofocus = false
  private var didAutofocus = false
  private var quoteBars: [UIView] = []
  private let blockViews = NSHashTable<UIView>.weakObjects()
  private var needsSelectionReveal = false
  weak var model: CommunityEditorViewModel?
  lazy var photoClipboard = PhotoClipboard()
  var systemUndoManager: UndoManager? { super.undoManager }
  override var undoManager: UndoManager? { super.undoManager ?? model?.history }
  override var frame: CGRect {
    willSet {
      if newValue.size != frame.size { revealVisibleSelection() }
    }
  }
  override var bounds: CGRect {
    willSet {
      if newValue.size != bounds.size { revealVisibleSelection() }
    }
  }

  override init(frame: CGRect, textContainer: NSTextContainer?) {
    super.init(frame: frame, textContainer: textContainer)
    configurePaste()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    configurePaste()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil { revealSelection() }
  }

  func revealSelection() {
    needsSelectionReveal = true
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    updateQuoteBars()
    guard needsSelectionReveal,
      window != nil, bounds.width > 0, bounds.height > 0,
      let range = selectedTextRange else { return }
    needsSelectionReveal = false
    if let layout = textLayoutManager { layout.ensureLayout(for: layout.documentRange) }
    revealCaret(caretRect(for: range.end))
    if autofocus, !didAutofocus {
      didAutofocus = true
      becomeFirstResponder()
    }
  }

  func registerBlockView(_ view: UIView) {
    blockViews.add(view)
  }

  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    if self.point(inside: point, with: event) {
      for box in blockViews.allObjects where box.isDescendant(of: self) {
        let local = box.convert(point, from: self)
        if let hit = box.hitTest(local, with: event) { return hit }
      }
    }
    return super.hitTest(point, with: event)
  }

  override func copy(_ sender: Any?) {
    let text = photoClipboard.captureSelection()
    super.copy(sender)
    photoClipboard.remember(text)
  }

  override func cut(_ sender: Any?) {
    let text = photoClipboard.captureSelection()
    super.cut(sender)
    photoClipboard.remember(text)
  }
}

private extension PhotoTextArea {
  private func updateQuoteBars() {
    let ranges = EditorQuote.ranges(in: textStorage)
    let emptyLine = selectedRange.location == textStorage.length
      && (textStorage.length == 0 || textStorage.string.hasSuffix("\n"))
      && EditorQuote.matches(typingAttributes[.paragraphStyle])
    let count = ranges.count + (emptyLine ? 1 : 0)
    while quoteBars.count > count { quoteBars.removeLast().removeFromSuperview() }
    while quoteBars.count < count {
      let bar = UIView()
      bar.backgroundColor = .tertiaryLabel
      bar.layer.cornerRadius = MarkdownQuoteStyle.radius
      bar.isUserInteractionEnabled = false
      quoteBars.append(bar)
      addSubview(bar)
    }
    for (index, range) in ranges.enumerated() {
      quoteBars[index].frame = quoteFrame(range)
    }
    if emptyLine { quoteBars.last?.frame = quoteFrame(selectedRange) }
  }

  private func quoteFrame(_ range: NSRange) -> CGRect {
    guard let first = position(from: beginningOfDocument, offset: range.location),
      let last = position(from: first, offset: range.length),
      let span = textRange(from: first, to: last)
    else { return .zero }
    let rects = selectionRects(for: span).map(\.rect)
    let top = rects.first ?? caretRect(for: first)
    let bottom = rects.last ?? top
    let height = bottom.maxY - top.minY
    guard height > 0, height.isFinite else { return .zero }
    return CGRect(
      x: textContainerInset.left + textContainer.lineFragmentPadding, y: top.minY,
      width: MarkdownQuoteStyle.width, height: height)
  }

  private func revealVisibleSelection() {
    guard !needsSelectionReveal, isFirstResponder, let range = selectedTextRange else { return }
    let visible = bounds.inset(by: adjustedContentInset)
    if visible.intersects(caretRect(for: range.end)) { needsSelectionReveal = true }
  }

  private func revealCaret(_ caret: CGRect) {
    let visible = bounds.inset(by: adjustedContentInset).inset(by: textContainerInset)
    var offset = contentOffset
    if caret.minY < visible.minY {
      offset.y += caret.minY - visible.minY
    } else if caret.maxY > visible.maxY {
      offset.y += caret.maxY - visible.maxY
    }
    setContentOffset(offset, animated: false)
  }

  private func configurePaste() {
    smartInsertDeleteType = .no
    let configuration = UIPasteConfiguration(forAccepting: NSAttributedString.self)
    configuration.addTypeIdentifiers(forAccepting: UIImage.self)
    configuration.addAcceptableTypeIdentifiers([PhotoFragment.typeIdentifier])
    pasteConfiguration = configuration
  }
}

extension PhotoTextView.Coordinator: UITextDragDelegate, UITextDropDelegate {
  func textDraggableView(
    _ textDraggableView: UIView & UITextDraggable,
    itemsForDrag request: any UITextDragRequest
  ) -> [UIDragItem] {
    guard let view = textDraggableView as? PhotoTextArea else { return request.suggestedItems }
    let start = view.offset(from: view.beginningOfDocument, to: request.dragRange.start)
    if start >= 0, start < view.textStorage.length,
      view.textStorage.attribute(.attachment, at: start, effectiveRange: nil)
        is EditorBlockAttachment
    {
      return []
    }
    return request.suggestedItems
  }

  func textDroppableView(
    _ textDroppableView: UIView & UITextDroppable,
    proposalForDrop drop: any UITextDropRequest
  ) -> UITextDropProposal {
    guard let block = drop.dropSession.items.first?.localObject as? EditorBlockAttachment else {
      return drop.suggestedProposal
    }
    guard block.model === model, drop.dropSession.items.count == 1 else {
      return UITextDropProposal(operation: .cancel)
    }
    let proposal = UITextDropProposal(operation: .move)
    proposal.dropPerformer = .delegate
    return proposal
  }

  func textDroppableView(
    _ textDroppableView: UIView & UITextDroppable,
    willPerformDrop drop: any UITextDropRequest
  ) {
    guard let view = textDroppableView as? PhotoTextArea,
      let block = drop.dropSession.items.first?.localObject as? EditorBlockAttachment,
      block.model === model
    else { return }
    let offset = view.offset(from: view.beginningOfDocument, to: drop.dropPosition)
    model.moveBlock(block, to: offset)
    view.layoutIfNeeded()
  }
}

private enum Constants {
  static let replyLines: CGFloat = 4
  static let editorInsets = UIEdgeInsets(top: 12, left: 18, bottom: 24, right: 18)
}
