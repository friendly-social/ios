import CommunityMarkdownService
import Foundation

enum EditorLink {
  static func url(from value: Any?) -> URL? { WebLinks.allowedURL(from: value) }
}
