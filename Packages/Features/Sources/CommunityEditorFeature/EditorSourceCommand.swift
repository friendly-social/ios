import Foundation

@MainActor enum EditorSourceCommand {
  case heading, bold, strike, inlineCode
  case link(URL)

  struct Change {
    let range: NSRange
    let replacement: String
    let caret: Int
  }

  func change(in source: String, selection: NSRange) -> Change? {
    guard selection.location >= 0, selection.length >= 0,
      selection.location <= source.utf16.count,
      selection.length <= source.utf16.count - selection.location,
      source.isEditorBoundary(selection.location), source.isEditorBoundary(NSMaxRange(selection)),
      let range = Range(selection, in: source)
    else { return nil }
    let body = String(source[range])
    switch self {
    case .heading:
      return headingChange(in: source as NSString, selection: selection)
    case .bold:
      return wrap(body, in: selection, with: "**")
    case .strike:
      return wrap(body, in: selection, with: "~~")
    case .inlineCode:
      let ticks = body.matches(of: /\x60+/).map { $0.0.count }.max() ?? 0
      return wrap(body, in: selection, with: String(repeating: "\u{60}", count: ticks + 1))
    case .link(let url):
      let label = body.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "[", with: "\\[")
        .replacingOccurrences(of: "]", with: "\\]")
      let replacement = "[" + label + "](" + PhotoMarkdownCodec.destination(url) + ")"
      let offset = label.isEmpty ? 1 : replacement.utf16.count
      return Change(range: selection, replacement: replacement, caret: selection.location + offset)
    }
  }
}

private extension EditorSourceCommand {
  private func headingChange(in text: NSString, selection: NSRange) -> Change {
    let start = text.lineRange(for: NSRange(location: selection.location, length: 0)).location
    let remove = text.substring(from: start).hasPrefix("# ")
    let caret = remove ? max(start, selection.location - 2) : selection.location + 2
    return Change(
      range: NSRange(location: start, length: remove ? 2 : 0), replacement: remove ? "" : "# ",
      caret: caret)
  }

  private func wrap(_ body: String, in range: NSRange, with token: String) -> Change {
    let touchesFence = body.hasPrefix("\u{60}") || body.hasSuffix("\u{60}")
    let needsSpace =
      touchesFence
      || (body.hasPrefix(" ") && body.hasSuffix(" ") && !body.allSatisfy(\.isWhitespace))
    let padding = token.hasPrefix("\u{60}") && needsSpace ? " " : ""
    let content = padding + body + padding
    return Change(
      range: range, replacement: token + content + token,
      caret: range.location + token.utf16.count + content.utf16.count)
  }
}

extension String {
  func isEditorBoundary(_ offset: Int) -> Bool {
    let source = self as NSString
    guard offset >= 0, offset <= source.length else { return false }
    return offset == source.length
      || source.rangeOfComposedCharacterSequence(at: offset).location == offset
  }
}
