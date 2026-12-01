import CommunityMarkdownService
import CommunityService
import Foundation

enum ActivityPreview {
  static func text(_ rich: CommunityRichText?) -> String {
    guard let rich else { return "" }
    let mentions = rich.entities.mapValues { entity in
      switch entity { case let .mention(owner): owner.nickname }
    }
    guard let document = try? MarkdownDocument(source: rich.markdown, mentions: mentions) else {
      return String(rich.markdown.prefix(240))
    }
    let text = document.plainText.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return String(text.prefix(240))
  }
}
