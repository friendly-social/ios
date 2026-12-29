import Foundation
import Markdown

enum EditorMarkdownBlock {
  case code
  case media(String)

  @MainActor func insertion(in input: NSAttributedString, selection: NSRange, source: Bool)
    -> (range: NSRange, terminator: String) {
    switch self {
    case .code:
      let selected = input.attributedSubstring(from: selection)
      let containsPhoto = source
        ? PhotoMarkdownCodec.containsPendingPhotos(selected.string)
        : selected.editorPlainText.contains("\u{fffc}")
      return (containsPhoto ? NSRange(location: NSMaxRange(selection), length: 0) : selection, "")
    case .media:
      let caret = NSMaxRange(selection)
      let position = source ? Self.safeInsertion(in: input.string, at: caret) : nil
      return (NSRange(location: position?.end ?? caret, length: 0), position?.terminator ?? "")
    }
  }

  static func fence(for code: String) -> String {
    let longest = code.matches(of: /`+/).map { $0.0.count }.max() ?? 0
    return String(repeating: "`", count: max(3, longest + 1))
  }

  @MainActor func render(selection: NSAttributedString) -> (source: String, caret: Int) {
    switch self {
    case let .media(markup): return (markup, markup.utf16.count + 2)
    case .code:
      let literal = selection.editorPlainText
      let fence = Self.fence(for: literal)
      return ("\(fence)\n\(literal)\n\(fence)", fence.count + 1)
    }
  }
}

private extension EditorMarkdownBlock {
  private static func safeInsertion(in source: String, at caret: Int) -> (
    end: Int, terminator: String
  )? {
    let text = source as NSString
    let prefix = text.substring(to: caret)
    let line = prefix.components(separatedBy: "\n").count
    let document = Document(parsing: source, options: [.disableSmartOpts])
    let utf8Lines = source.utf8.split(separator: 10, omittingEmptySubsequences: false)
    if let end = endOfLink(in: document, source: source, lines: utf8Lines, at: caret) {
      return (end, "")
    }
    for block in document.children where block is CodeBlock {
      guard let span = block.range, (span.lowerBound.line...span.upperBound.line).contains(line)
      else { continue }
      let lines = source.components(separatedBy: "\n")
      let last = min(span.upperBound.line, lines.count)
      guard last >= span.lowerBound.line else { return nil }
      let end = min(text.length, lines.prefix(last).reduce(0) { $0 + $1.utf16.count + 1 })
      let firstLine = lines[span.lowerBound.line - 1].trimmingCharacters(in: .whitespaces)
      guard let mark = firstLine.first, mark == "`" || mark == "~" else { return (end, "") }
      let fence = firstLine.prefix { $0 == mark }
      let lastLine = lines[last - 1].trimmingCharacters(in: .whitespacesAndNewlines)
      let closed = last > span.lowerBound.line && lastLine.count >= fence.count
        && lastLine.allSatisfy { $0 == mark }
      return (end, closed ? "" : "\n" + fence)
    }
    return nil
  }

  private static func endOfLink(
    in node: any Markup,
    source: String,
    lines: [Substring.UTF8View],
    at caret: Int
  ) -> Int? {
    guard let bounds = node.range?.bounds(in: source, lines: lines) else { return nil }
    let range = NSRange(bounds, in: source)
    guard range.location < caret, caret < NSMaxRange(range) else { return nil }
    if node is Markdown.Image || node is Markdown.Link || node is InlineCode {
      return NSMaxRange(range)
    }
    for child in node.children {
      if let end = endOfLink(in: child, source: source, lines: lines, at: caret) { return end }
    }
    return nil
  }
}
