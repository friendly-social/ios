import Foundation

extension MarkdownDocument {
  public var plainText: String {
    var result = ""
    visitPlainText { text, _ in
      result.append(text)
      return true
    }
    return result
  }

  /// Visits text in reading order. Return false to stop before the next fragment.
  public func visitPlainText(_ visit: (_ text: String, _ mentionID: String?) -> Bool) {
    _ = Self.visitBlocks(blocks, visit)
  }

  public var textSegments: [AttributedString] {
    var result: [AttributedString] = []
    _ = mappingText { result.append($0); return $0 }
    return result
  }

  public func replacingTextSegments(with text: [AttributedString]) throws -> Self {
    var index = 0
    let result = mappingText { original in
      defer { index += 1 }
      return text.indices.contains(index) ? MarkdownLinks.detecting(in: text[index]) : original
    }
    guard index == text.count else { throw TextReplacementError.countMismatch }
    return result
  }
}

private extension MarkdownDocument {
  private typealias TextVisitor = (String, String?) -> Bool

  private static func visitBlocks(_ blocks: [Block], _ visit: TextVisitor) -> Bool {
    visitSeparated(blocks, visit) { block in
      switch block.kind {
      case let .paragraph(content), let .heading(_, content): visitInlines(content, visit)
      case let .quote(children): visitBlocks(children, visit)
      case let .list(items): visitSeparated(items, visit) { visitBlocks($0.blocks, visit) }
      case let .code(_, text), let .unsupported(text): visit(text, nil)
      case let .table(table):
        visitSeparated(table.rows.lazy.flatMap(\.cells), visit) { visitInlines($0, visit) }
      case .divider: true
      }
    }
  }

  private static func visitInlines(_ content: [Inline], _ visit: TextVisitor) -> Bool {
    content.allSatisfy { inline in
      switch inline.kind {
      case let .text(text): visit(String(text.characters), nil)
      case let .mention(name, entityID): visit(String(name.characters), entityID)
      case let .media(media): visit(media.label, nil)
      case let .image(_, alt, _, _): visit(alt, nil)
      }
    }
  }

  private static func visitSeparated<S: Sequence>(
    _ elements: S,
    _ visit: TextVisitor,
    _ body: (S.Element) -> Bool
  ) -> Bool {
    for (index, element) in elements.enumerated() {
      if index > 0, !visit(" ", nil) { return false }
      if !body(element) { return false }
    }
    return true
  }

  private enum TextReplacementError: Error { case countMismatch }

  private func mappingText(_ transform: (AttributedString) -> AttributedString) -> Self {
    Self(blocks: blocks.map { Self.mappingText(in: $0, transform: transform) })
  }

  private static func mappingText(in block: Block, transform: (AttributedString) -> AttributedString) -> Block {
    let kind: Block.Kind
    switch block.kind {
    case let .paragraph(content): kind = .paragraph(mappingText(in: content, transform: transform))
    case let .heading(level, content):
      kind = .heading(level: level, content: mappingText(in: content, transform: transform))
    case let .quote(blocks): kind = .quote(blocks.map { mappingText(in: $0, transform: transform) })
    case let .list(items):
      kind = .list(items.map { item in
        ListItem(id: item.id, marker: item.marker, checked: item.checked,
          blocks: item.blocks.map { mappingText(in: $0, transform: transform) })
      })
    case let .table(table): kind = .table(mappingText(in: table, transform: transform))
    case .code, .divider, .unsupported: return block
    }
    return Block(id: block.id, kind: kind)
  }

  private static func mappingText(in content: [Inline], transform: (AttributedString) -> AttributedString) -> [Inline] {
    content.map { inline in
      guard case let .text(text) = inline.kind else { return inline }
      return Inline(id: inline.id, kind: .text(transform(text)))
    }
  }

  private static func mappingText(in table: Table, transform: (AttributedString) -> AttributedString) -> Table {
    Table(alignments: table.alignments, rows: table.rows.map { row in
      Table.Row(id: row.id, cells: row.cells.map { mappingText(in: $0, transform: transform) })
    })
  }
}
