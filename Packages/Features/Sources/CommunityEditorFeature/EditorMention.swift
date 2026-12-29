import Foundation
import UIKit

@MainActor
final class EditorMention: NSTextAttachment {
  let id: String
  let label: String

  init(id: String, name: String) {
    self.id = id
    label = "@" + name
    super.init(data: nil, ofType: nil)
    allowsTextAttachmentView = true
  }

  required init?(coder: NSCoder) { nil }

  override var usesTextAttachmentView: Bool { true }

  var text: NSAttributedString {
    NSAttributedString(attachment: self)
  }

  override func viewProvider(
    for parentView: UIView?,
    location: any NSTextLocation,
    textContainer: NSTextContainer?
  ) -> NSTextAttachmentViewProvider? {
    let provider = MentionViewProvider(
      textAttachment: self,
      parentView: parentView,
      textLayoutManager: textContainer?.textLayoutManager,
      location: location
    )
    provider.tracksTextAttachmentViewBounds = true
    return provider
  }
}

private final class MentionViewProvider: NSTextAttachmentViewProvider {
  override func loadView() {
    guard let mention = textAttachment as? EditorMention else { return }
    let name = mention.label
    view = MainActor.assumeIsolated {
      let label = UILabel()
      label.font = .preferredFont(forTextStyle: .body)
      label.adjustsFontForContentSizeCategory = true
      label.textColor = .link
      label.text = name
      label.isUserInteractionEnabled = false
      label.isAccessibilityElement = true
      return label
    }
  }

  override func attachmentBounds(
    for attributes: [NSAttributedString.Key: Any],
    location: any NSTextLocation,
    textContainer: NSTextContainer?,
    proposedLineFragment: CGRect,
    position: CGPoint
  ) -> CGRect {
    guard let mention = textAttachment as? EditorMention else { return .zero }
    let font = UIFont.preferredFont(forTextStyle: .body)
    let size = (mention.label as NSString).size(withAttributes: [.font: font])
    let width = min(ceil(size.width), proposedLineFragment.width)
    return CGRect(x: 0, y: font.descender, width: width, height: ceil(font.lineHeight))
  }
}

extension NSAttributedString {
  @MainActor var editorPlainText: String {
    var result = ""
    EditorTextRuns.enumerate(self) { attributes, range in
      let mention = attributes[.attachment] as? EditorMention
      let code = attributes[.attachment] as? CodeAttachment
      let media = attributes[.attachment] as? MediaAttachment
      let label = code?.code ?? media?.markdown ?? mention?.label
      result += label ?? (string as NSString).substring(with: range)
    }
    return result
  }
}

struct MentionQuery: Equatable {
  let range: NSRange
  let value: String

  @MainActor init?(text: NSAttributedString, selection: NSRange) {
    let string = text.string
    guard selection.length == 0, let caret = Range(selection, in: string)?.lowerBound else {
      return nil
    }
    let before = string[..<caret]
    let query = before.reversed().prefix(while: Self.isNicknameCharacter)
    let start = string.index(caret, offsetBy: -query.count)
    guard let at = before[..<start].indices.last, string[at] == "@",
          at == string.startIndex || !Self.isNicknameCharacter(string[string.index(before: at)])
    else { return nil }
    let end = string[caret...].prefix(while: Self.isNicknameCharacter).endIndex
    range = NSRange(at..<end, in: string)
    let attributes = text.attributes(at: range.location, effectiveRange: nil)
    guard attributes[.link] == nil,
          EditorTextAttributes.formatBits(in: attributes) & EditorTextFormat.code.rawValue == 0
    else { return nil }
    value = String(string[start..<caret])
  }
}

private extension MentionQuery {
  private static func isNicknameCharacter(_ character: Character) -> Bool {
    character.isLetter || character.isNumber || character == "_" || character == "-"
  }
}
