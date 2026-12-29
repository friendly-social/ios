@testable import CommunityMarkdownService
import Foundation
@testable import LinkEditorFeature
import Testing

@MainActor
struct LinkEditorViewModelTests {
  @Test func preservesExplicitPostLinksWithoutAPublicDomain() throws {
    let url = try #require(URL(string: "http://localhost/page"))
    var applied: URL?
    let model = LinkEditorViewModel(address: url.absoluteString, kind: .hyperlink) { applied = $0 }
    #expect(model.originalURL == url)
    #expect(model.canApply)
    model.apply()
    #expect(applied == url)
  }

  @Test(arguments: [
    "hello",
    "https://",
    "name@example.com",
    "Visit https://example.org",
    "https://one.org https://two.org"
  ])
  func cannotApplyAnIncompleteOrPartialLink(_ address: String) {
    var applied = false
    let model = LinkEditorViewModel(address: "", limit: 2048) { _ in applied = true }
    model.updateAddress(address)
    #expect(!model.canApply)
    model.apply()
    #expect(!applied)
  }

  @Test func normalizesABareDomainOnlyOnExplicitApply() {
    var applied: URL?
    let model = LinkEditorViewModel(address: "", limit: 2048) { applied = $0 }
    model.updateAddress(" example.org/about ")
    #expect(model.canApply)
    #expect(applied == nil)
    model.apply()
    #expect(applied?.absoluteString == "https://example.org/about")
  }

  @Test func normalizationCannotExceedTheLinkLimit() {
    let model = LinkEditorViewModel(address: "", limit: 16) { _ in }
    model.updateAddress("example.org/path")
    #expect(!model.canApply)
  }

  @Test func reusesTheDetectorThatFindsLinksInPosts() {
    let address = "https://example.org/about?one=1&two=2"
    let matches = WebLinks.matches(in: address)
    #expect(matches.count == 1)
    #expect(WebLinks.normalizedURL(from: address) == matches.first?.url)
  }
}
