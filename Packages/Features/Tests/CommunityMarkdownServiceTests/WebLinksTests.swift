@testable import CommunityMarkdownService
import Foundation
import Testing

struct WebLinksTests {
  @Test func acceptsURLAndStringAttributesAndRejectsOtherValues() throws {
    let url = try #require(URL(string: "https://example.org"))
    #expect(WebLinks.allowedURL(from: url) == url)
    #expect(WebLinks.allowedURL(from: url.absoluteString) == url)
    #expect(WebLinks.allowedURL(from: 42) == nil)
    #expect(WebLinks.allowedURL(from: nil) == nil)
    #expect(WebLinks.allowedURL(from: "mailto:tester@example.org") == nil)
  }

  @Test func detectorRangesUseUTF16OffsetsAfterEmoji() throws {
    let address = "https://example.org/about?one=1&two=2"
    let text = "🙂 " + address
    let matches = WebLinks.matches(in: text)
    #expect(matches.count == 1)
    let match = try #require(matches.first)
    #expect(match.range.location == 3)
    let range = try #require(Range(match.range, in: text))
    #expect(String(text[range]) == address)
    #expect(match.url.absoluteString == address)
  }
}
