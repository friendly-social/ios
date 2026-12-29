import CommunityMarkdownService
import SwiftUI
import UIKit

package extension EnvironmentValues {
  @Entry var selectsMarkdownText = false
}

struct SelectableMarkdownText: UIViewRepresentable {
  let runs: [MarkdownDocument.Inline.Kind]
  let highlights: @MainActor (String) -> Bool
  let onMentionTapped: ((String) -> Void)?
  @Environment(\.font) private var font
  @Environment(\.fontResolutionContext) private var fontContext
  @Environment(\.openURL) private var openURL

  func makeUIView(context: Context) -> UITextView {
    let view = ParagraphView(frame: .zero, textContainer: nil)
    view.backgroundColor = .clear
    view.isEditable = false
    view.isSelectable = true
    view.isScrollEnabled = false
    view.textContainerInset = .zero
    view.textContainer.lineFragmentPadding = 0
    view.delegate = context.coordinator
    view.linkTextAttributes = [.foregroundColor: UIColor.tintColor]
    view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return view
  }

  func updateUIView(_ view: UITextView, context: Context) {
    context.coordinator.onMentionTapped = onMentionTapped
    context.coordinator.openURL = openURL
    let text = attributedText(font: (font ?? .body).resolve(in: fontContext).ctFont as UIFont)
    if !view.attributedText.isEqual(to: text) { view.attributedText = text }
  }

  func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
    guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
    let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
    return CGSize(width: width, height: ceil(size.height))
  }

  func makeCoordinator() -> Coordinator { Coordinator() }

  final class Coordinator: NSObject, UITextViewDelegate {
    var onMentionTapped: ((String) -> Void)?
    var openURL: OpenURLAction?

    func textView(
      _ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction
    ) -> UIAction? {
      switch textItem.content {
      case let .tag(id):
        return UIAction { [weak self] _ in self?.onMentionTapped?(id) }
      case let .link(url):
        return UIAction { [weak self] _ in self?.openURL?(url) }
      default:
        return defaultAction
      }
    }
  }
}

extension SelectableMarkdownText {
  func attributedText(font: UIFont) -> NSAttributedString {
    let text = NSMutableAttributedString(string: "")
    for run in runs {
      switch run {
      case let .text(value):
        for span in value.runs {
          let string = String(value[span.range].characters)
          text.append(NSAttributedString(string: string, attributes: attributes(span, font: font)))
        }
      case let .mention(name, id):
        let active = highlights(id)
        var style: [NSAttributedString.Key: Any] = [
          .font: font,
          .foregroundColor: active ? UIColor.white : UIColor.label,
          Constants.mentionBackground: active ? UIColor.tintColor : UIColor.tertiarySystemFill,
        ]
        if onMentionTapped != nil { style[.textItemTag] = id }
        else { style[.link] = name.link }
        text.append(NSAttributedString(string: String(name.characters), attributes: style))
      case .image, .media:
        break
      }
    }
    return text
  }
}

private extension SelectableMarkdownText {
  private func attributes(
    _ run: AttributedString.Runs.Run, font: UIFont
  ) -> [NSAttributedString.Key: Any] {
    let intent = run.inlinePresentationIntent ?? []
    let base = intent.contains(.code)
      ? UIFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular) : font
    var traits = base.fontDescriptor.symbolicTraits
    if intent.contains(.stronglyEmphasized) { traits.insert(.traitBold) }
    if intent.contains(.emphasized) { traits.insert(.traitItalic) }
    let descriptor = base.fontDescriptor.withSymbolicTraits(traits) ?? base.fontDescriptor
    var attributes: [NSAttributedString.Key: Any] = [
      .font: UIFont(descriptor: descriptor, size: base.pointSize),
      .foregroundColor: UIColor.label,
    ]
    if intent.contains(.strikethrough) {
      attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
    }
    attributes[.link] = run.link
    return attributes
  }
}

private final class ParagraphView: UITextView {
  private var backgrounds: [UIView] = []

  override func layoutSubviews() {
    super.layoutSubviews()
    var index = 0
    let all = NSRange(location: 0, length: textStorage.length)
    textStorage.enumerateAttribute(Constants.mentionBackground, in: all) { value, range, _ in
      guard let color = value as? UIColor,
        let start = position(from: beginningOfDocument, offset: range.location),
        let end = position(from: start, offset: range.length),
        let span = textRange(from: start, to: end)
      else { return }
      for item in selectionRects(for: span) where item.rect.width > 0 {
        let background = mentionBackground(at: index)
        background.backgroundColor = color
        background.frame = item.rect.insetBy(dx: -Constants.mentionPadding, dy: 0)
        index += 1
      }
    }
    while backgrounds.count > index { backgrounds.removeLast().removeFromSuperview() }
  }
}

private extension ParagraphView {
  private func mentionBackground(at index: Int) -> UIView {
    if backgrounds.indices.contains(index) { return backgrounds[index] }
    let view = UIView()
    view.isUserInteractionEnabled = false
    view.layer.cornerRadius = Constants.mentionRadius
    insertSubview(view, at: 0)
    backgrounds.append(view)
    return view
  }
}

private enum Constants {
  static let mentionBackground = NSAttributedString.Key("markdownMentionBackground")
  static let mentionRadius: CGFloat = 6
  static let mentionPadding: CGFloat = 2
}
