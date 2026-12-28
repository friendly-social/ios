import CommunityMarkdownService
import Foundation

struct MarkdownInlineContent: Identifiable {
  let id: Int
  let kind: Kind

  enum Kind {
    case text([MarkdownDocument.Inline.Kind])
    case media(MarkdownMedia)
    case image(MarkdownDocument.Photo?, alt: String, width: Double?, height: Double?)

    var isImage: Bool {
      if case .image = self { return true }
      return false
    }
  }

  static func make(_ content: [MarkdownDocument.Inline]) -> [Self] {
    var result: [Self] = []
    var pending: [MarkdownDocument.Inline.Kind] = []
    var textStart: Int?
    func appendMedia(_ kind: Kind, id: Int) {
      if let textStart { result.append(.init(id: textStart, kind: .text(pending))) }
      pending.removeAll(keepingCapacity: true)
      textStart = nil
      result.append(.init(id: id, kind: kind))
    }
    for (index, inline) in content.enumerated() {
      switch inline.kind {
      case let .image(_, alt, width, height):
        appendMedia(.image(inline.photo, alt: alt, width: width, height: height), id: inline.id)
      case let .media(media):
        appendMedia(.media(media), id: inline.id)
      case let .text(value):
        let text = textWithoutImageSeparators(value, at: index, in: content)
        guard !text.characters.isEmpty else { continue }
        textStart = textStart ?? inline.id
        pending.append(.text(text))
      case .mention:
        textStart = textStart ?? inline.id
        pending.append(inline.kind)
      }
    }
    if let textStart { result.append(.init(id: textStart, kind: .text(pending))) }
    return result
  }
}

private extension MarkdownInlineContent {
  private static func textWithoutImageSeparators(
    _ text: AttributedString, at index: Int, in content: [MarkdownDocument.Inline]
  ) -> AttributedString {
    var text = text
    if index > 0, case .image = content[index - 1].kind, text.characters.first == "\n" {
      text = AttributedString(text[text.characters.index(after: text.startIndex)...])
    }
    if index + 1 < content.count, case .image = content[index + 1].kind,
       text.characters.last == "\n" {
      text = AttributedString(text[..<text.characters.index(before: text.endIndex)])
    }
    return text
  }
}
