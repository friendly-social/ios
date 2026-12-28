import Foundation

package extension MarkdownDocument {
  struct Photo: Identifiable, Sendable {
    // Repeated URLs are separate occurrences, including in truncated previews.
    package let id = UUID()
    package let url: URL
    package let alt: String

    init(url: URL, alt: String) {
      self.url = url
      self.alt = alt
    }
  }

  var photos: [Photo] { blocks.flatMap(\.photos) }
}

private extension MarkdownDocument.Block {
  var photos: [MarkdownDocument.Photo] {
    switch kind {
    case let .paragraph(content), let .heading(_, content):
      content.compactMap(\.photo)
    case let .quote(children):
      children.flatMap(\.photos)
    case let .list(items):
      items.flatMap { $0.blocks.flatMap(\.photos) }
    case let .table(table):
      table.rows.flatMap { $0.cells.flatMap { $0.compactMap(\.photo) } }
    case .code, .divider, .unsupported:
      []
    }
  }
}
