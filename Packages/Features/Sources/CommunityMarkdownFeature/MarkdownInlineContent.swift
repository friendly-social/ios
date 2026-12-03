import CommunityMarkdownService
import Foundation

struct MarkdownInlineContent: Identifiable {
  let id: Int
  let kind: MarkdownDocument.Inline.Kind

  static func make(_ content: [MarkdownDocument.Inline]) -> [Self] {
    var result: [Self] = []
    for (index, inline) in content.enumerated() {
      let text: AttributedString
      switch inline.kind {
      case let .text(value): text = textWithoutImageSeparators(value, at: index, in: content)
      case let .mention(name, _): text = name
      case .image:
        result.append(Self(id: inline.id, kind: inline.kind))
        continue
      }
      guard !text.characters.isEmpty else { continue }
      if let last = result.last, case var .text(previous) = last.kind {
        previous.append(text)
        result[result.count - 1] = Self(id: last.id, kind: .text(previous))
      } else {
        result.append(Self(id: inline.id, kind: .text(text)))
      }
    }
    return result
  }
}

private extension MarkdownInlineContent {
  private static func textWithoutImageSeparators(
    _ text: AttributedString, at index: Int, in content: [MarkdownDocument.Inline]
  ) -> AttributedString {
    var text = text
    if index > 0, content[index - 1].kind.isImage, text.characters.first == "\n" {
      text = AttributedString(text[text.characters.index(after: text.startIndex)...])
    }
    if index + 1 < content.count, content[index + 1].kind.isImage, text.characters.last == "\n" {
      text = AttributedString(text[..<text.characters.index(before: text.endIndex)])
    }
    return text
  }
}

extension MarkdownDocument.Inline.Kind {
  var isImage: Bool {
    switch self {
    case .image: true
    case .text, .mention: false
    }
  }
}
