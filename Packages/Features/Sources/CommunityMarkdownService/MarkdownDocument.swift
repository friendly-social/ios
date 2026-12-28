import Foundation
import Markdown

/// UI-independent projection of the GFM AST. No parser types cross the module boundary.
public struct MarkdownDocument: Sendable {
  public struct Block: Identifiable, Sendable {
    public let id: String
    public let kind: Kind
    package let originalCode: String?

    init(id: String, kind: Kind, originalCode: String? = nil) {
      self.id = id
      self.kind = kind
      self.originalCode = originalCode
    }

    public indirect enum Kind: Sendable {
      case paragraph([Inline])
      case heading(level: Int, content: [Inline])
      case quote([Block])
      case list([ListItem])
      case code(language: String?, text: String)
      case table(Table)
      case divider
      case unsupported(String)
    }
  }

  public struct Inline: Identifiable, Sendable {
    public let id: Int
    public let kind: Kind
    package let photo: Photo?

    init(id: Int, kind: Kind) {
      self.id = id
      self.kind = kind
      if case let .image(url?, alt, _, _) = kind {
        photo = Photo(url: url, alt: alt)
      } else {
        photo = nil
      }
    }

    public enum Kind: Sendable {
      case text(AttributedString)
      case mention(AttributedString, entityID: String)
      case media(MarkdownMedia)
      case image(url: URL?, alt: String, width: Double? = nil, height: Double? = nil)
    }
  }

  public struct ListItem: Identifiable, Sendable {
    public let id: String
    public let marker: String
    public let checked: Bool?
    public let blocks: [Block]
  }

  public struct Table: Sendable {
    public enum Alignment: Sendable { case leading, center, trailing }
    public struct Row: Identifiable, Sendable {
      public let id: Int
      public let cells: [[Inline]]
    }
    public let alignments: [Alignment]
    public let rows: [Row]
  }

  public let blocks: [Block]

  @concurrent
  public static func prepare(source: String, mentions: [String: String] = [:]) async -> Self? {
    try? Self(source: source, mentions: mentions)
  }

  init(blocks: [Block]) {
    self.blocks = blocks
  }

  public init(source: String, mentions: [String: String] = [:]) throws {
    let document = Document(parsing: source, options: [.disableSmartOpts])
    blocks = Self.blocks(in: document, path: "root", mentions: mentions)
  }

  static func inlineText(in node: any Markup) -> AttributedString {
    inlines(in: node).reduce(into: AttributedString()) { result, inline in
      if case let .text(text) = inline.kind { result.append(text) }
    }
  }
}

private extension MarkdownDocument {
  private static func inlines(in node: any Markup, mentions: [String: String] = [:]) -> [Inline] {
    var builder = MarkdownInlineBuilder(mentions: mentions)
    return builder.build(node)
  }

  private static func blocks(
    in node: any Markup,
    path: String,
    mentions: [String: String]
  ) -> [Block] {
    node.children.enumerated().map { offset, child in
      let id = "\(path).\(offset)"
      let kind: Block.Kind
      switch child {
      case let paragraph as Paragraph:
        let content = inlines(in: paragraph, mentions: mentions)
        if let media = MarkdownMedia.youtube(in: content) {
          kind = .paragraph([Inline(id: 0, kind: .media(media))])
        } else {
          kind = .paragraph(content)
        }
      case let heading as Heading:
        kind = .heading(level: heading.level, content: inlines(in: heading, mentions: mentions))
      case let quote as BlockQuote:
        kind = .quote(blocks(in: quote, path: id, mentions: mentions))
      case let list as OrderedList:
        kind = .list(items(in: list, path: id, start: Int(list.startIndex), mentions: mentions))
      case let list as UnorderedList:
        kind = .list(items(in: list, path: id, start: nil, mentions: mentions))
      case let code as CodeBlock:
        kind = .code(language: code.language, text: code.code)
      case let table as Markdown.Table:
        kind = .table(makeTable(table, mentions: mentions))
      case is ThematicBreak:
        kind = .divider
      case let html as HTMLBlock:
        if let content = mentionBlock(html.rawHTML, mentions: mentions) {
          kind = .paragraph(content)
        } else if let media = MarkdownMedia.html(html.rawHTML) {
          kind = .paragraph([Inline(id: 0, kind: .media(media))])
        } else if let image = HTMLImageParser.parse(html.rawHTML) {
          kind = .paragraph([Inline(id: 0, kind: image)])
        } else {
          kind = .unsupported(html.rawHTML)
        }
      default:
        kind = .unsupported(child.format())
      }
      return Block(id: id, kind: kind)
    }
  }

  private static func mentionBlock(_ source: String, mentions: [String: String]) -> [Inline]? {
    guard let tag = CommunityEntityReference(openingTag: source),
          let name = mentions[tag.id] else { return nil }
    var suffix = source[tag.end...]
    let closing = CommunityEntityReference.closingTag
    if suffix.hasPrefix(closing) { suffix = suffix.dropFirst(closing.count) }
    while suffix.last?.isNewline == true { suffix = suffix.dropLast() }
    let mention = Inline(id: 0, kind: .mention(AttributedString("@" + name), entityID: tag.id))
    guard !suffix.isEmpty else { return [mention] }
    return [mention, Inline(id: 1, kind: .text(AttributedString(String(suffix))))]
  }

  private static func makeTable(_ table: Markdown.Table, mentions: [String: String]) -> Table {
    let alignments: [Table.Alignment] = table.columnAlignments.map {
      switch $0 {
      case .center: .center
      case .right: .trailing
      default: .leading
      }
    }
    let header = table.head.children.map { inlines(in: $0, mentions: mentions) }
    let head = Table.Row(id: 0, cells: header)
    let rows = table.body.children.enumerated().map { index, row in
      Table.Row(id: index + 1, cells: row.children.map { inlines(in: $0, mentions: mentions) })
    }
    return Table(alignments: alignments, rows: [head] + rows)
  }

  private static func items(
    in node: any Markup,
    path: String,
    start: Int?,
    mentions: [String: String]
  ) -> [ListItem] {
    node.children.enumerated().compactMap { index, child in
      guard let item = child as? Markdown.ListItem else { return nil }
      let checked: Bool? = item.checkbox.map { $0 == .checked }
      let id = "\(path).\(index)"
      return ListItem(
        id: id, marker: start.map { "\($0 + index)." } ?? "•", checked: checked,
        blocks: blocks(in: item, path: id, mentions: mentions)
      )
    }
  }
}

private struct MarkdownInlineBuilder {
  typealias Inline = MarkdownDocument.Inline
  let mentions: [String: String]
  private var result: [Inline] = []
  private var mediaClosingTag: String?
  private var awaitsClosingTag = false
  private var pending = AttributedString()

  init(mentions: [String: String]) { self.mentions = mentions }

  mutating func build(_ node: any Markup) -> [Inline] {
    for child in node.children { walk(child, attributes: AttributeContainer()) }
    flush()
    return result
  }
}

private extension MarkdownInlineBuilder {
  private static func inlineAttributes(
    for node: any Markup, inheriting attributes: AttributeContainer
  ) -> AttributeContainer {
    var attributes = attributes
    switch node {
    case is Strong:
      attributes.inlinePresentationIntent = (attributes.inlinePresentationIntent ?? []).union(.stronglyEmphasized)
    case is Emphasis:
      attributes.inlinePresentationIntent = (attributes.inlinePresentationIntent ?? []).union(.emphasized)
    case is Strikethrough:
      attributes.inlinePresentationIntent = (attributes.inlinePresentationIntent ?? []).union(.strikethrough)
    case is InlineCode:
      attributes.inlinePresentationIntent = (attributes.inlinePresentationIntent ?? []).union(.code)
    case let link as Markdown.Link:
      if let destination = link.destination, let url = URL(string: destination), MarkdownCodec.isAllowedLink(url) {
        attributes.link = url
      }
    default: break
    }
    return attributes
  }

  private mutating func flush() {
    if !pending.characters.isEmpty {
      result.append(Inline(id: result.count, kind: .text(MarkdownLinks.detecting(in: pending))))
      pending = AttributedString()
    }
  }

  private mutating func appendMention(
    _ name: String,
    entityID: String,
    attributes: AttributeContainer
  ) {
    flush()
    let text = AttributedString("@" + name, attributes: attributes)
    result.append(Inline(id: result.count, kind: .mention(text, entityID: entityID)))
  }

  private mutating func walk(_ node: any Markup, attributes: AttributeContainer) {
    let attributes = Self.inlineAttributes(for: node, inheriting: attributes)
    switch node {
    case let image as Markdown.Image:
      if let source = image.source, source.hasPrefix(CommunityEntityReference.imagePrefix) {
        if let reference = CommunityEntityReference(imageSource: source),
           let name = mentions[reference.id] {
          appendMention(name, entityID: reference.id, attributes: attributes)
          return
        }
        pending.append(AttributedString(image.format(), attributes: attributes))
        return
      }
      flush()
      let url = image.source.flatMap(URL.init(string:)).flatMap { MarkdownCodec.isAllowedLink($0) ? $0 : nil }
      result.append(Inline(id: result.count, kind: .image(url: url, alt: image.plainText)))
      return
    case let text as Markdown.Text:
      pending.append(AttributedString(text.string, attributes: attributes))
      return
    case let code as InlineCode:
      pending.append(AttributedString(code.code, attributes: attributes))
      return
    case is SoftBreak, is LineBreak:
      pending.append(AttributedString("\n", attributes: attributes))
      return
    case let html as InlineHTML:
      if html.rawHTML.lowercased() == mediaClosingTag {
        mediaClosingTag = nil
        return
      }
      if let media = MarkdownMedia.html(html.rawHTML) {
        flush()
        result.append(Inline(id: result.count, kind: .media(media)))
        mediaClosingTag = media.kind == .audio ? "</audio>" : "</video>"
        return
      }
      if awaitsClosingTag, html.rawHTML == CommunityEntityReference.closingTag {
        awaitsClosingTag = false
        return
      }
      if let tag = CommunityEntityReference(openingTag: html.rawHTML),
         let name = mentions[tag.id] {
        appendMention(name, entityID: tag.id, attributes: attributes)
        awaitsClosingTag = true
        return
      }
      if let image = HTMLImageParser.parse(html.rawHTML) {
        flush()
        result.append(Inline(id: result.count, kind: image))
      } else {
        pending.append(AttributedString(html.rawHTML, attributes: attributes))
      }
      return
    default: break
    }
    for child in node.children { walk(child, attributes: attributes) }
  }
}
