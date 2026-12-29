import Foundation
import UIKit

@MainActor struct EditorSelection {
  let text: NSAttributedString
  let range: NSRange

  var link: (range: NSRange, url: URL)? {
    guard range.location >= 0, range.location <= text.length, range.length >= 0,
      range.length <= text.length - range.location else {
      return nil
    }
    if range.length == 0 {
      if range.location > 0, let previous = link(at: range.location - 1) { return previous }
      return range.location < text.length ? link(at: range.location) : nil
    }
    var found: (range: NSRange, url: URL)?
    text.enumerateAttribute(.link, in: range) { value, span, stop in
      guard value != nil, let link = link(at: span.location) else { return }
      found = link
      stop.pointee = true
    }
    return found
  }

  func formatting(typing: [NSAttributedString.Key: Any]) -> EditorFormatting {
    if range.length == 0 {
      var bits = EditorTextAttributes.formatBits(in: typing)
      let paragraph = (text.string as NSString).paragraphRange(for: range)
      if paragraph.length > 0 {
        let quote = EditorTextFormat.quote.rawValue
        let active = EditorQuote.isQuoted(text, at: paragraph.location)
        bits = active ? bits | quote : bits & ~quote
      }
      return EditorFormatting(common: bits, present: bits)
    }
    var common: Int?
    var present = 0
    text.enumerateAttributes(in: range) { attributes, _, _ in
      guard attributes[.attachment] == nil else { return }
      let bits = EditorTextAttributes.formatBits(in: attributes)
      common = (common ?? bits) & bits
      present |= bits
    }
    return EditorFormatting(common: common ?? 0, present: present)
  }
}

private extension EditorSelection {
  private func link(at index: Int) -> (range: NSRange, url: URL)? {
    var span = NSRange()
    let value = text.attribute(
      .link, at: index, longestEffectiveRange: &span, in: NSRange(location: 0, length: text.length))
    guard let url = EditorLink.url(from: value) else { return nil }
    return (span, url)
  }
}

struct EditorFormatting {
  let common: Int
  let present: Int

  var isActive: Bool { present != 0 }

  func state(for format: EditorTextFormat) -> CommunityEditorViewModel.FormatState {
    if common & format.rawValue != 0 { return .on }
    return present & format.rawValue != 0 ? .mixed : .off
  }
}

struct EditorInsertionAnchor {
  private(set) var range: NSRange

  init(_ range: NSRange) { self.range = range }

  mutating func update(from original: String, to current: String) {
    guard !original.utf8.elementsEqual(current.utf8) else { return }
    let prefix = zip(original, current).prefix { $0.utf8.elementsEqual($1.utf8) }
    let start = prefix.reduce(0) { $0 + $1.0.utf16.count }
    guard start < NSMaxRange(range) else { return }
    let old = original.dropFirst(prefix.count)
    let new = current.dropFirst(prefix.count)
    let suffix = zip(old.reversed(), new.reversed()).prefix { $0.utf8.elementsEqual($1.utf8) }
    let oldEnd = original.utf16.count - suffix.reduce(0) { $0 + $1.0.utf16.count }
    if oldEnd <= range.location && start < range.location {
      range.location += current.utf16.count - original.utf16.count
    } else {
      // A delayed insertion must not delete text typed over the original selection.
      range = NSRange(location: min(start, range.location), length: 0)
    }
  }
}
