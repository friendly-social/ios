import CommunityMarkdownService
import Foundation

enum EditorLink {
  static func url(from value: Any?) -> URL? {
    let url: URL?
    if let value = value as? URL { url = value }
    else if let value = value as? String { url = URL(string: value) }
    else { url = nil }
    guard let url, MarkdownCodec.isAllowedLink(url) else { return nil }
    return url
  }
}
