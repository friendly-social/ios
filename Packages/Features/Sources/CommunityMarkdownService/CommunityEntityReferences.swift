import Markdown

public struct CommunityEntityReferences {
  public let ids: Set<String>
  package let orderedIDs: [String]

  public init(source: String) {
    self.init(document: Document(parsing: source, options: [.disableSmartOpts]))
  }

  public init(document: Document) {
    orderedIDs = document.referencedEntityIDs
    ids = Set(orderedIDs)
  }
}

public struct CommunityEntityReference {
  static let imagePrefix = "friendly://entity?id="
  static let closingTag = "</friendly-entity>"

  public let id: String
  let end: String.Index

  public static func markdown(id: String) -> String {
    "![](\(imagePrefix)\(id))"
  }

  public init?(imageSource: String) {
    guard imageSource.hasPrefix(Self.imagePrefix),
          let value = Int64(imageSource.dropFirst(Self.imagePrefix.count)) else { return nil }
    id = String(value)
    end = imageSource.endIndex
  }

  init?(openingTag source: String) {
    guard let match = source.prefixMatch(of: /<friendly-entity \s*id="([0-9]+)"\s*>/),
          let value = Int64(match.1) else { return nil }
    id = String(value)
    end = match.range.upperBound
  }
}

private extension Markup {
  var referencedEntityIDs: [String] {
    let reference: CommunityEntityReference?
    switch self {
    case let image as Markdown.Image:
      reference = image.source.flatMap(CommunityEntityReference.init(imageSource:))
    case let html as InlineHTML:
      reference = CommunityEntityReference(openingTag: html.rawHTML)
    case let html as HTMLBlock:
      reference = CommunityEntityReference(openingTag: html.rawHTML)
    default:
      return children.flatMap(\.referencedEntityIDs)
    }
    return reference.map { [$0.id] } ?? []
  }
}
