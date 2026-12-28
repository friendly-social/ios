import CommunityMarkdownFeature
import Foundation
import UIKit

public enum EditorTextFormat: Int, CaseIterable, Identifiable {
  case bold = 1
  case italic = 2
  case strike = 4
  case code = 8
  case quote = 16
  public var id: Self { self }
}

@MainActor
enum EditorTextAttributes {
  static func update(
    _ text: NSMutableAttributedString,
    range: NSRange,
    transform: (Int) -> Int
  ) {
    text.enumerateAttributes(in: range, options: .reverse) { attributes, span, _ in
      guard attributes[.attachment] == nil else { return }
      var updated = make(formatBits: transform(formatBits(in: attributes)))
      updated[.link] = EditorLink.url(from: attributes[.link])
      text.setAttributes(updated, range: span)
    }
  }

  static func make(formatBits: Int) -> [NSAttributedString.Key: Any] {
    let strike = formatBits & EditorTextFormat.strike.rawValue != 0
      ? NSUnderlineStyle.single.rawValue : 0
    var attributes: [NSAttributedString.Key: Any] = [
      .font: font(for: formatBits), .foregroundColor: UIColor.label, .strikethroughStyle: strike,
    ]
    if formatBits & EditorTextFormat.quote.rawValue != 0 {
      attributes[.paragraphStyle] = EditorQuote.style
    }
    return attributes
  }

  static func formatBits(in attributes: [NSAttributedString.Key: Any]) -> Int {
    let quoted = EditorQuote.matches(attributes[.paragraphStyle])
    var bits = quoted ? EditorTextFormat.quote.rawValue : 0
    if let font = attributes[.font] as? UIFont {
      let traits = font.fontDescriptor.symbolicTraits
      if traits.contains(.traitBold) { bits |= EditorTextFormat.bold.rawValue }
      if traits.contains(.traitItalic) { bits |= EditorTextFormat.italic.rawValue }
      if traits.contains(.traitMonoSpace) { bits |= EditorTextFormat.code.rawValue }
    }
    if let strike = attributes[.strikethroughStyle] as? Int, strike != 0 {
      bits |= EditorTextFormat.strike.rawValue
    }
    return bits
  }
}

private extension EditorTextAttributes {
  private static func font(for bits: Int) -> UIFont {
    let size = UIFont.preferredFont(forTextStyle: .body).pointSize
    let weight: UIFont.Weight = bits & EditorTextFormat.bold.rawValue != 0 ? .bold : .regular
    let base: UIFont = bits & EditorTextFormat.code.rawValue != 0
      ? .monospacedSystemFont(ofSize: size, weight: weight)
      : .preferredFont(forTextStyle: .body)
    var traits = base.fontDescriptor.symbolicTraits
    if bits & EditorTextFormat.bold.rawValue != 0 { traits.insert(.traitBold) }
    if bits & EditorTextFormat.italic.rawValue != 0 { traits.insert(.traitItalic) }
    return UIFont(descriptor: base.fontDescriptor.withSymbolicTraits(traits) ?? base.fontDescriptor,
      size: size)
  }
}

@MainActor enum EditorQuote {
  static let style: NSParagraphStyle = {
    let style = NSMutableParagraphStyle()
    style.firstLineHeadIndent = MarkdownQuoteStyle.indent
    style.headIndent = MarkdownQuoteStyle.indent
    return style
  }()

  static func matches(_ value: Any?) -> Bool {
    guard let paragraph = value as? NSParagraphStyle else { return false }
    return paragraph.headIndent == style.headIndent
      && paragraph.firstLineHeadIndent == style.firstLineHeadIndent
  }

  static func isQuoted(_ text: NSAttributedString, at index: Int) -> Bool {
    matches(text.attribute(.paragraphStyle, at: index, effectiveRange: nil))
  }

  static func apply(to text: NSMutableAttributedString, range: NSRange, enabled: Bool) {
    guard enabled else {
      text.removeAttribute(.paragraphStyle, range: range)
      return
    }
    let source = text.string as NSString
    var start = range.location
    while start < NSMaxRange(range) {
      let line = source.paragraphRange(for: NSRange(location: start, length: 0))
      if !containsBlock(text, in: line) {
        text.addAttribute(.paragraphStyle, value: style, range: line)
      }
      start = NSMaxRange(line)
    }
  }

  static func ranges(in text: NSAttributedString) -> [NSRange] {
    var ranges: [NSRange] = []
    let all = NSRange(location: 0, length: text.length)
    let source = text.string as NSString
    text.enumerateAttribute(.paragraphStyle, in: all) { value, range, _ in
      guard matches(value) else { return }
      let paragraph = source.paragraphRange(for: range)
      if let last = ranges.last, NSMaxRange(last) >= paragraph.location {
        ranges[ranges.count - 1] = NSUnionRange(last, paragraph)
      } else {
        ranges.append(paragraph)
      }
    }
    return ranges
  }

  private static func containsBlock(_ text: NSAttributedString, in range: NSRange) -> Bool {
    var found = false
    text.enumerateAttribute(.attachment, in: range) { value, _, stop in
      if value is EditorBlockAttachment || value is PhotoAttachment {
        found = true
        stop.pointee = true
      }
    }
    return found
  }
}
