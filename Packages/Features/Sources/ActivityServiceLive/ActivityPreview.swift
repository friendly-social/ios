import CommunityMarkdownService
import Foundation

enum ActivityPreview {
  static func text(_ source: String) -> String {
    guard let document = try? MarkdownDocument(source: source) else { return String(source.prefix(240)) }
    let text = document.plainText.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return String(text.prefix(240))
  }
}
