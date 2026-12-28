import CommunityMarkdownService
import Foundation
import Markdown
import UIKit

@MainActor enum PhotoMarkdownCodec {
  static func requiresSourceEditing(_ source: String, mentions: [String: String] = [:]) -> Bool {
    requiresSourceEditing(EditorDocument(source), mentions: mentions)
  }

  static func requiresSourceEditing(_ input: EditorDocument, mentions: [String: String]) -> Bool {
    !supported(input.markup, mentions: mentions)
  }

  static func containsPendingPhotos(_ source: String) -> Bool {
    return !EditorDocument(source).pending.isEmpty
  }

  static func decode(
    _ source: String,
    mentions: [String: String] = [:],
    preview: (URL) -> UIImage? = { _ in nil }
  ) -> NSAttributedString {
    decode(EditorDocument(source), mentions: mentions, preview: preview)
  }

  static func decode(
    _ input: EditorDocument,
    mentions: [String: String],
    preview: (URL) -> UIImage?
  ) -> NSAttributedString {
    let source = input.source
    let markup = input.markup
    guard supported(markup, mentions: mentions),
      let document = try? MarkdownDocument(source: source, mentions: mentions)
    else {
      return NSAttributedString(
        string: source, attributes: EditorTextAttributes.make(formatBits: 0))
    }
    let result = NSMutableAttributedString(string: "")
    var imageURLs = images(in: markup).makeIterator()
    let spans = markup.children.map(\.range)
    let lines = source.utf8.split(separator: 10, omittingEmptySubsequences: false)
    for (index, block) in document.blocks.enumerated() {
      if index > 0 {
        let previous = spans[index - 1]?.upperBound.line ?? 0
        let current = spans[index]?.lowerBound.line ?? previous + 2
        let prior = document.blocks[index - 1]
        let separator = block.media != nil || prior.media != nil || prior.isQuote
        let count = max(1, current - previous - (separator ? 1 : 0))
        result.append(plain(String(repeating: "\n", count: count)))
      }
      if let attachment = attachment(for: block, span: spans[index], source: source, lines: lines) {
        result.append(NSAttributedString(attachment: attachment))
        if index == document.blocks.count - 1 { result.append(plain("\n")) }
      } else if case let .quote(children) = block.kind {
        appendQuote(children, to: result, images: &imageURLs, preview: preview)
      } else if case let .paragraph(inlines) = block.kind {
        append(inlines, to: result, images: &imageURLs, preview: preview)
      }
    }
    return result
  }

  static func destination(_ url: URL) -> String {
    url.absoluteString
      .replacingOccurrences(of: "(", with: "%28")
      .replacingOccurrences(of: ")", with: "%29")
  }

  static func encode(_ text: NSAttributedString) -> String {
    let quotes = EditorQuote.ranges(in: text)
    guard !quotes.isEmpty else { return encodeContent(text) }
    var markdown = ""
    var start = 0
    for quote in quotes {
      let prefix = NSRange(location: start, length: quote.location - start)
      markdown += encodeContent(text.attributedSubstring(from: prefix))
      markdown += encodeQuote(text.attributedSubstring(from: quote))
      start = NSMaxRange(quote)
      if start < text.length { markdown += "\n" }
    }
    let tail = NSRange(location: start, length: text.length - start)
    return markdown + encodeContent(text.attributedSubstring(from: tail))
  }
}

private extension PhotoMarkdownCodec {
  private static func encodeQuote(_ text: NSAttributedString) -> String {
    let source = text.string as NSString
    var result = ""
    var start = 0
    while start < text.length {
      var end = 0
      var contentsEnd = 0
      source.getParagraphStart(nil, end: &end, contentsEnd: &contentsEnd,
        for: NSRange(location: start, length: 0))
      let range = NSRange(location: start, length: contentsEnd - start)
      result += "> " + encodeContent(text.attributedSubstring(from: range))
      if end > contentsEnd { result += "\n" }
      start = end
    }
    return result
  }

  private static func encodeContent(_ text: NSAttributedString) -> String {
    let codec = MarkdownCodec()
    var pending = AttributedString()
    var result = ""
    var followsMedia = false
    EditorTextRuns.enumerate(text) { attributes, range in
      let raw = (text.string as NSString).substring(with: range)
      if let block = attributes[.attachment] as? EditorBlockAttachment {
        result += codec.encode(pending)
        pending = AttributedString()
        append(block, to: &result, in: text.string as NSString, after: NSMaxRange(range),
          followsMedia: followsMedia)
        followsMedia = block is MediaAttachment
        return
      } else if let mention = attributes[.attachment] as? EditorMention {
        result += codec.encode(pending) + CommunityEntityReference.markdown(id: mention.id)
        pending = AttributedString()
      } else if let photo = attributes[.attachment] as? PhotoAttachment {
        result += codec.encode(pending)
        pending = AttributedString()
        let destination = destination(photo.sourceURL)
        let alt = photo.alt.replacingOccurrences(of: "\\", with: "\\\\")
          .replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
        result += "![\(alt)](\(destination))"
      } else {
        pending.append(textRun(raw, attributes: attributes))
      }
      if followsMedia && !raw.allSatisfy(\.isNewline) { followsMedia = false }
    }
    return result + codec.encode(pending)
  }

  private static func attachment(
    for block: MarkdownDocument.Block, span: SourceRange?,
    source: String, lines: [Substring.UTF8View]
  ) -> EditorBlockAttachment? {
    if case let .code(language, body) = block.kind {
      let code = body.hasSuffix("\n") ? String(body.dropLast()) : body
      return CodeAttachment(code: code, language: language ?? "")
    }
    guard let media = block.media, let bounds = span?.bounds(in: source, lines: lines) else {
      return nil
    }
    return MediaAttachment(markdown: String(source[bounds]), media: media)
  }

  // Markdown requires a blank line around media. Two adjacent players share that separator.
  private static func append(
    _ block: EditorBlockAttachment, to result: inout String, in source: NSString, after end: Int,
    followsMedia: Bool
  ) {
    let media = block is MediaAttachment
    if !result.isEmpty && !followsMedia {
      if !result.hasSuffix("\n") { result += "\n" }
      if media { result += "\n" }
    }
    result += block.markdown
    guard end < source.length else { return }
    let hasBreak = source.character(at: end) == 10
    if !hasBreak { result += "\n" }
    if media && (!hasBreak || end + 1 < source.length) { result += "\n" }
  }

  private static func supported(_ node: any Markup, mentions: [String: String]) -> Bool {
    switch node {
    case let quote as BlockQuote:
      guard quote.parent is Document, quote.childCount > 0,
        quote.children.allSatisfy({ $0 is Paragraph }) else { return false }
    case let html as HTMLBlock:
      return html.parent is Document && MarkdownMedia.html(html.rawHTML) != nil
    case let paragraph as Paragraph where paragraph.children.contains(where: { $0 is InlineHTML }):
      guard paragraph.parent is Document else { return false }
      let tags = paragraph.children.compactMap { ($0 as? InlineHTML)?.rawHTML }
      return tags.count == paragraph.childCount && MarkdownMedia.html(tags.joined()) != nil
    case is Markdown.CodeBlock: return node.parent is Document
    case let image as Markdown.Image:
      if let source = image.source, let reference = CommunityEntityReference(imageSource: source),
         mentions[reference.id] != nil {
        return image.title == nil && image.childCount == 0 && image.parent is Paragraph
      }
      guard !(image.parent?.parent is BlockQuote), image.title == nil,
        let value = image.source, let url = URL(string: value), PhotoAttachment.isValidSource(url)
      else { return false }
      return image.parent is Paragraph
    case let link as Markdown.Link:
      guard link.title == nil, let value = link.destination, EditorLink.url(from: value) != nil else { return false }
    case is Document, is Paragraph, is Markdown.Text, is Strong, is Emphasis,
         is Strikethrough, is InlineCode, is SoftBreak, is LineBreak: break
    default: return false
    }
    return node.children.allSatisfy { supported($0, mentions: mentions) }
  }

  private static func appendQuote(
    _ children: [MarkdownDocument.Block], to result: NSMutableAttributedString,
    images: inout IndexingIterator<[URL]>, preview: (URL) -> UIImage?
  ) {
    let start = result.length
    for child in children {
      guard case let .paragraph(inlines) = child.kind else { continue }
      if result.length > start { result.append(plain("\n\n")) }
      append(inlines, to: result, images: &images, preview: preview)
    }
    let range = NSRange(location: start, length: result.length - start)
    result.addAttribute(.paragraphStyle, value: EditorQuote.style, range: range)
  }

  private static func append(
    _ inlines: [MarkdownDocument.Inline], to result: NSMutableAttributedString,
    images: inout IndexingIterator<[URL]>, preview: (URL) -> UIImage?
  ) {
    for inline in inlines {
      switch inline.kind {
      case let .text(text): result.append(editable(text))
      case let .media(media):
        var label = AttributedString(media.label)
        label.link = media.url
        result.append(editable(label))
      case let .mention(name, id):
        _ = images.next()
        result.append(EditorMention(id: id, name: String(name.characters.dropFirst())).text)
      case let .image(url, alt, _, _):
        let original = images.next()
        guard let url = url ?? original else { continue }
        let id = PhotoAttachment.localID(url) ?? UUID()
        let photo = PhotoAttachment(id: UUID(), sourceID: id, sourceURL: url, preview: preview(url))
        photo.ready = PhotoAttachment.localID(url) == nil
        photo.alt = alt
        result.append(NSAttributedString(attachment: photo))
      }
    }
  }

  private static func images(in node: any Markup) -> [URL] {
    if let image = node as? Markdown.Image { return image.source.flatMap(URL.init(string:)).map { [$0] } ?? [] }
    return node.children.flatMap { images(in: $0) }
  }

  private static func plain(_ value: String) -> NSAttributedString {
    NSAttributedString(string: value, attributes: EditorTextAttributes.make(formatBits: 0))
  }

  private static func editable(_ text: AttributedString) -> NSAttributedString {
    let result = NSMutableAttributedString(string: "")
    for run in text.runs {
      let intent = run.inlinePresentationIntent ?? []
      let bits = formats.reduce(0) { $0 | (intent.contains($1.1) ? $1.0.rawValue : 0) }
      var attributes = EditorTextAttributes.make(formatBits: bits)
      attributes[.link] = run.link
      result.append(NSAttributedString(string: String(text[run.range].characters), attributes: attributes))
    }
    return result
  }

  private static var formats: [(EditorTextFormat, InlinePresentationIntent)] {
    [(.bold, .stronglyEmphasized), (.italic, .emphasized), (.strike, .strikethrough), (.code, .code)]
  }

  private static func textRun(_ raw: String, attributes: [NSAttributedString.Key: Any]) -> AttributedString {
    var result = AttributedString(raw)
    let bits = EditorTextAttributes.formatBits(in: attributes)
    result.inlinePresentationIntent = formats.reduce(into: []) { intent, format in
      if bits & format.0.rawValue != 0 { intent.insert(format.1) }
    }
    result.link = EditorLink.url(from: attributes[.link])
    return result
  }
}

private extension MarkdownDocument.Block {
  var isQuote: Bool {
    if case .quote = kind { return true }
    return false
  }

  var media: MarkdownMedia? {
    guard case let .paragraph(inlines) = kind, inlines.count == 1,
      case let .media(media) = inlines.first?.kind
    else { return nil }
    return media
  }
}
