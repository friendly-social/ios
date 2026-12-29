import UIKit

@MainActor enum EditorBlocks {
  struct Move {
    let origin: NSRange
    let offset: Int
  }

  static func range(of block: EditorBlockAttachment, in text: NSAttributedString) -> NSRange? {
    var found: NSRange?
    EditorTextRuns.enumerate(text) { attrs, r in
      if attrs[.attachment] as? EditorBlockAttachment === block { found = r }
    }
    return found
  }

  static func move(
    _ block: EditorBlockAttachment, in text: NSAttributedString, to target: Int
  ) -> Move? {
    guard let origin = removalRange(of: block, in: text), text.string.isEditorBoundary(target)
    else { return nil }
    guard target < origin.location || target > NSMaxRange(origin) else { return nil }
    return Move(origin: origin, offset: target > origin.location ? target - origin.length : target)
  }

  static func insertion(
    _ fragment: NSAttributedString, replacing range: NSRange, in text: NSAttributedString
  ) -> NSAttributedString {
    let source = text.string as NSString
    let input = fragment.string as NSString
    var breaks = IndexSet()
    EditorTextRuns.enumerate(fragment) { attributes, span in
      let item = attributes[.attachment]
      guard item is EditorBlockAttachment || item is PhotoAttachment else { return }
      let left = span.location
      let right = NSMaxRange(span)
      let before = left == 0 ? range.location : left
      let after = right == input.length ? NSMaxRange(range) : right
      if before > 0, (left == 0 ? source : input).character(at: before - 1) != Constants.lineFeed {
        breaks.insert(left)
      }
      let tail = right == input.length ? source : input
      if after == tail.length || tail.character(at: after) != Constants.lineFeed {
        breaks.insert(right)
      }
    }
    guard !breaks.isEmpty else { return fragment }
    let result = NSMutableAttributedString(attributedString: fragment)
    let newline = NSAttributedString(
      string: "\n", attributes: EditorTextAttributes.make(formatBits: 0))
    for offset in breaks.reversed() { result.insert(newline, at: offset) }
    return result
  }
}

private extension EditorBlocks {
  private static func removalRange(
    of block: EditorBlockAttachment, in text: NSAttributedString
  ) -> NSRange? {
    guard var origin = range(of: block, in: text) else { return nil }
    let source = text.string as NSString
    if NSMaxRange(origin) < source.length,
      source.character(at: NSMaxRange(origin)) == Constants.lineFeed
    {
      origin.length += 1
    }
    return origin
  }
}

private enum Constants {
  static let lineFeed: unichar = 10
}
