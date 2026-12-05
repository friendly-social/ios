import CommunityMarkdownService
import Foundation
import Testing

struct MarkdownMentionTests {
  @Test(arguments: [
    "Hello ![](friendly://entity?id=0)!",
    "Hello <friendly-entity id=\"0\"></friendly-entity>!",
    "Hello ![](friendly://entity?id=000)!",
    "Hello <friendly-entity   id=\"000\"  ></friendly-entity>!",
  ])
  func rendersMentionWithoutTranslatingItsName(source: String) throws {
    let document = try MarkdownDocument(source: source, mentions: ["0": "Alice"])
    #expect(document.plainText == "Hello @Alice!")
    var fragments: [String] = []
    document.visitPlainText { text, id in
      fragments.append(text)
      return id != "0"
    }
    #expect(fragments == ["Hello ", "@Alice"])
    #expect(document.textSegments.map { String($0.characters) } == ["Hello ", "!"])
    let translated = try document.replacingTextSegments(with: ["Привет ", "!"])
    #expect(translated.plainText == "Привет @Alice!")
    #expect(MarkdownExcerpt(document: document).document.plainText == "Hello @Alice!")
  }

  @Test func mentionPreservesItsParentLink() throws {
    let source = "[![](friendly://entity?id=0)](https://example.com)"
    let document = try MarkdownDocument(source: source, mentions: ["0": "Alice"])
    guard case let .paragraph(inlines)? = document.blocks.first?.kind,
          case let .mention(text, entityID)? = inlines.first?.kind else {
      Issue.record("Expected linked mention")
      return
    }
    #expect(entityID == "0")
    #expect(text.link == URL(string: "https://example.com"))
  }

  @Test func excerptMarksAnInterruptedMention() throws {
    let source = String(repeating: "x", count: 395) + " ![](friendly://entity?id=0)"
    let name = String(repeating: "a", count: 90)
    let document = try MarkdownDocument(source: source, mentions: ["0": name])
    let excerpt = MarkdownExcerpt(document: document)
    #expect(excerpt.isTruncated)
    #expect(excerpt.document.plainText.hasSuffix("@aaa…"))
  }

  @Test func rendersStandaloneHTMLBlock() throws {
    let source = "<friendly-entity   id=\"0\"  ></friendly-entity>"
    let document = try MarkdownDocument(source: source, mentions: ["0": "Alice"])
    #expect(document.plainText == "@Alice")
  }

  @Test func rendersHTMLBlockWithoutDroppingFollowingContent() throws {
    let source = """
      <friendly-entity id="000">
      Following text
      """
    let document = try MarkdownDocument(source: source, mentions: ["0": "Alice"])
    #expect(document.plainText == "@Alice\nFollowing text")
  }

  @Test func doesNotInterpretEscapedEntity() throws {
    let source = #"\<friendly-entity id="0"></friendly-entity>"#
    let document = try MarkdownDocument(source: source, mentions: ["0": "Alice"])
    #expect(!document.plainText.contains("@Alice"))
  }

  @Test func preservesUnknownAndCodeReferences() throws {
    let source = "`![](friendly://entity?id=0)` ![](friendly://entity?id=9)"
    let document = try MarkdownDocument(source: source, mentions: ["0": "Alice"])
    #expect(document.plainText.contains("friendly://entity?id=0"))
    #expect(document.plainText.contains("friendly://entity?id=9"))
    #expect(!document.plainText.contains("@Alice"))
  }

  @Test func referencesIgnoreCodeAndEscapedMarkup() {
    let source = """
      ![](friendly://entity?id=1) <friendly-entity id="2"></friendly-entity>
      `![](friendly://entity?id=3)` \\![](friendly://entity?id=4)
      ```
      ![](friendly://entity?id=5)
      ```
      """
    #expect(CommunityEntityReferences(source: source).ids == ["1", "2"])
  }

  @Test func referencesHandleDuplicateMentions() {
    let source = """
      Hello <friendly-entity id="1"></friendly-entity>
      ![](friendly://entity?id=1)
      """
    #expect(CommunityEntityReferences(source: source).ids == ["1"])
  }

  @Test func referencesUseCanonicalIDsAndRejectOverflow() {
    let source = """
      ![](friendly://entity?id=001) <friendly-entity id="002"></friendly-entity>
      ![](friendly://entity?id=9223372036854775807)
      ![](friendly://entity?id=9223372036854775808)
      """
    #expect(CommunityEntityReferences(source: source).ids == ["1", "2", "9223372036854775807"])
  }

  @Test func referencesParseHtmlBlocks() {
    let source = """
      <friendly-entity   id="002"  >
      Following text
      """
    #expect(CommunityEntityReferences(source: source).ids == ["2"])
  }
}
