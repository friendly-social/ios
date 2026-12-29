@testable import CommunityMarkdownFeature
@testable import CommunityMarkdownService
import Foundation
import FriendlyUIKit
import SwiftUI
import SyntaxHighlightingService
import SyntaxHighlightingServiceLive
import Testing
import UIKit
@testable import VideoPlayerFeature
import WebKit

@MainActor struct MarkdownSwiftUIRenderTests {
  @Test func selectableParagraphPreservesLinksStylesAndMentionText() throws {
    let url = try #require(URL(string: "https://example.org"))
    var link = AttributedString("Read")
    link.link = url
    link.inlinePresentationIntent = [.stronglyEmphasized, .emphasized]
    let paragraph = SelectableMarkdownText(
      runs: [.text(link), .text(" "), .mention("@Mira", entityID: "0")],
      highlights: { $0 == "0" },
      onMentionTapped: { _ in }
    )
    let text = paragraph.attributedText(font: .preferredFont(forTextStyle: .body))
    #expect(text.string == "Read @Mira")
    #expect(text.attribute(.link, at: 0, effectiveRange: nil) as? URL == url)
    let font = try #require(text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
    #expect(font.fontDescriptor.symbolicTraits.contains([.traitBold, .traitItalic]))
    #expect(text.attribute(.textItemTag, at: 5, effectiveRange: nil) as? String == "0")
  }

  @Test(arguments: ["_blank", "_self"])
  func youtubeWatchLinkOpensOutsideTheEmbed(target: String) async throws {
    let expected = try #require(URL(string: "https://www.youtube.com/watch?v=aqz-KE-bpKQ&t=12"))
    var opened: [URL] = []
    let coordinator = YoutubeEmbedView.Coordinator(openURL: OpenURLAction { url in
      opened.append(url)
      return .handled
    })
    let configuration = WKWebViewConfiguration()
    configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
    let view = WKWebView(frame: .zero, configuration: configuration)
    view.navigationDelegate = coordinator
    view.uiDelegate = coordinator
    view.loadHTMLString("""
      <a id="watch" href="\(expected.absoluteString)" target="\(target)">Watch on YouTube</a>
      <script>document.getElementById('watch').click()</script>
      """, baseURL: nil)
    for _ in 0..<100 where opened.isEmpty {
      try await Task.sleep(for: .milliseconds(50))
    }
    #expect(opened == [expected])
    #expect(view.url != expected)
  }

  @Test(arguments: [
    "https://www.youtube.com/embed/aqz-KE-bpKQ",
    "https://youtube.com.example.org/watch?v=aqz-KE-bpKQ",
    "https://www.youtube.com/watch?v=invalid",
  ])
  func youtubeDoesNotRedirectEmbeddedOrUnrelatedContent(value: String) throws {
    let url = try #require(URL(string: value))
    #expect(!YoutubeEmbedView.Coordinator.isVideoLink(url))
  }

  @Test func videoAspectRatioUsesPresentationDimensions() {
    #expect(CGSize(width: 1080, height: 1920).videoAspectRatio == 9.0 / 16)
    #expect(CGSize(width: 1920, height: 1080).videoAspectRatio == 16.0 / 9)
    #expect(CGSize(width: 720, height: 720).videoAspectRatio == 1)
    #expect(CGSize.zero.videoAspectRatio == nil)
    #expect(CGSize(width: 100, height: 0).videoAspectRatio == nil)
    #expect(CGSize(width: CGFloat.infinity, height: 100).videoAspectRatio == nil)
  }

  @Test(arguments: [15.0, 17.0, 22.0])
  func codeBlockInheritsPostFontSize(size: Double) throws {
    let view = CodeBlockView(nil)
    view.setPointSize(size)
    view.display("let value = 42", language: "")
    #expect(view.field.font?.pointSize == CGFloat(size))
    #expect(view.field.font?.fontDescriptor.symbolicTraits.contains(.traitMonoSpace) == true)
    #expect(!view.field.isEditable)
    #expect(view.field.isSelectable)
    #expect(view.field.text == "let value = 42")
  }

  @Test func postCopyButtonHasCompactIconAndKeepsItsTapTarget() throws {
    let view = CodeBlockView(nil)
    view.display("print(42)", language: "swift")
    view.frame = CGRect(x: 0, y: 0, width: 260, height: view.height(for: 260))
    view.layoutIfNeeded()
    let (button, icon) = try copyControls(in: view)
    let size = icon.intrinsicContentSize
    #expect(size.width > 0 && size.width <= 18)
    #expect(size.height > 0 && size.height <= 18)
    #expect(button.currentTitle == nil)
    #expect(button.accessibilityLabel?.isEmpty == false)
    #expect(button.bounds.width >= 44)
    #expect(button.bounds.height >= 44)
    #expect(button.frame.maxX < view.bounds.width)
  }

  @Test func repeatedCopyReturnsToOriginalSymbol() async throws {
    let view = CodeBlockView(nil)
    view.display("print(42)", language: "swift")
    let (button, icon) = try copyControls(in: view)
    let initial = try #require(icon.image)
    button.sendActions(for: .touchUpInside)
    let confirmation = try #require(icon.image)
    #expect(confirmation != initial)
    button.sendActions(for: .touchUpInside)
    #expect(icon.image == confirmation)
    try await Task.sleep(for: .milliseconds(1200))
    #expect(icon.image == initial)
  }

  @Test func truncatedCodeCopiesAllLinesWithoutRenderingThem() throws {
    let source = (1...15).map { "line\($0)" }.joined(separator: "\n")
    let document = try MarkdownDocument(source: "~~~swift\n\(source)\n~~~")
    let excerpt = MarkdownExcerpt(document: document)
    let block = try #require(excerpt.document.blocks.first)
    guard case let .code(_, visible) = block.kind else {
      Issue.record("Expected a code block")
      return
    }
    #expect(!visible.contains("line15"))
    let view = CodeBlockView(nil)
    let original = try #require(block.originalCode)
    view.display(visible, language: "", originalCode: String(original.dropLast()))
    let board = UIPasteboard.withUniqueName()
    defer { UIPasteboard.remove(withName: board.name) }
    view.copyCode(to: board)
    #expect(view.field.text == visible)
    #expect(board.string == source)
  }

  @Test func postCodeScrollsHorizontallyAndCopiesOriginalText() throws {
    let view = CodeBlockView(nil)
    let line = String(repeating: "    let emoji = \"👋\"; ", count: 16)
    let source = line + "\n\t// комментарий\n"
    view.display(source, language: "")
    view.frame = CGRect(x: 0, y: 0, width: 260, height: view.height(for: 260))
    view.layoutIfNeeded()
    let scroll = try #require(view.field.superview as? UIScrollView)
    #expect(scroll.contentSize.width > scroll.bounds.width)
    #expect(view.height(for: 260) == view.height(for: 500))
    let board = UIPasteboard.withUniqueName()
    defer { UIPasteboard.remove(withName: board.name) }
    view.copyCode(to: board)
    #expect(board.string == source)
    view.display("short", language: "")
    view.layoutIfNeeded()
    #expect(scroll.contentSize.width == scroll.bounds.width)
    #expect(scroll.contentOffset == .zero)
  }

  @Test(arguments: ["swift", "kotlin", "python", "js"])
  func syntaxHighlightingPreservesLiteralCode(_ language: String) async throws {
    let service = SyntaxHighlightingService.liveValue
    let code = "let name = \"<тег> 🌍\"\r\n"
    let output = try #require(await service.highlight(source: code, language: language))
    #expect(String(output.characters).utf8.elementsEqual(code.utf8))
    #expect(output.runs.count > 1)
    #expect(await service.highlight(source: code, language: "unknown") == nil)
  }

  @Test(arguments: [
    "$x^2$", "$$\n\\frac{a}{b}\n$$", "Before $x_", "$$\\begin{matrix}{",
    "Price $5 and $10", "Text $x_i$ and **bold**", String(repeating: "$_{", count: 350),
  ])
  func mathFromServerRendersWithoutMathEngine(_ source: String) throws {
    let document = try MarkdownDocument(source: source)
    for projection in [document, MarkdownExcerpt(document: document).document] {
      let image = try render(MarkdownPreview(document: projection), appearance: .light)
      #expect(image.size.height > 0)
      #expect(!projection.plainText.isEmpty)
    }
  }

  @Test(arguments: MarkdownInlineSample.allCases, MarkdownRenderAppearance.allCases)
  func matchesNativeText(sample: MarkdownInlineSample, appearance: MarkdownRenderAppearance) throws {
    let actual = try render(MarkdownPreview(source: sample.source), appearance: appearance)
    let expected = try render(sample.expected, appearance: appearance)
    if actual.pngData() != expected.pngData() {
      Attachment.record(actual, named: "\(sample.rawValue)-actual.png")
      Attachment.record(expected, named: "\(sample.rawValue)-expected.png")
    }
    #expect(actual.size == expected.size)
    #expect(actual.pngData() == expected.pngData())
  }

  @Test(arguments: MarkdownRenderAppearance.allCases)
  func mentionHighlightPreservesLayout(appearance: MarkdownRenderAppearance) throws {
    let source = "Hello ![](friendly://entity?id=0) and ![](friendly://entity?id=1)!"
    let document = try MarkdownDocument(source: source, mentions: ["0": "Alice", "1": "Bob"])
    let neutral = try render(MarkdownPreview(document: document), appearance: appearance)
    let highlighted = try render(
      MarkdownPreview(document: document, highlightsMention: { $0 == "1" }),
      appearance: appearance
    )
    #expect(highlighted.size == neutral.size)
    #expect(highlighted.pngData() != neutral.pngData())
  }

  @Test(arguments: [CGFloat(136), CGFloat(220)])
  func activityPreviewKeepsWholeMentionAtLineEnd(width: CGFloat) throws {
    func snapshot(highlighted: Bool) throws -> Data? {
      let font = Font.body.monospaced()
      let pill = MentionAttachment(
        "@Alice",
        highlighted: highlighted,
        font: font,
        context: EnvironmentValues().fontResolutionContext
      )
      let view = Text("Post\n1234567890\(pill.text)").font(font).lineLimit(2).frame(width: width)
      return try render(view, appearance: .light).pngData()
    }
    let showsPill = try snapshot(highlighted: true) != snapshot(highlighted: false)
    #expect(showsPill == (width == 220))
  }

  @Test(
    .disabled("swift-cmark 0.9 incorrectly treats currency punctuation as emphasis delimiters"),
    arguments: MarkdownRenderAppearance.allCases
  )
  func currencyPunctuationRemainsLiteral(appearance: MarkdownRenderAppearance) throws {
    try expectLiteralRendering("*£*bravo.", appearance: appearance)
  }

  @Test(
    .disabled("swift-cmark 0.9 decodes an invalid eight-digit entity instead of preserving it"),
    arguments: MarkdownRenderAppearance.allCases
  )
  func invalidNumericEntityRemainsLiteral(appearance: MarkdownRenderAppearance) throws {
    try expectLiteralRendering("&#87654321;", appearance: appearance)
  }
}

private extension MarkdownSwiftUIRenderTests {
  private func copyControls(in view: CodeBlockView) throws -> (UIButton, UIImageView) {
    let button = try #require(view.subviews.compactMap { $0 as? UIButton }.first {
      $0.accessibilityIdentifier == "copyCode"
    })
    let icon = try #require(button.subviews.compactMap { $0 as? UIImageView }.first {
      $0.image != nil
    })
    return (button, icon)
  }

  private func expectLiteralRendering(_ source: String, appearance: MarkdownRenderAppearance) throws {
    let actual = try render(MarkdownPreview(source: source), appearance: appearance)
    let expected = try render(Text(verbatim: source), appearance: appearance)
    #expect(actual.pngData() == expected.pngData())
  }

  private func render(_ view: some View, appearance: MarkdownRenderAppearance) throws -> UIImage {
    let renderer = ImageRenderer(content: view
      .font(.body)
      .frame(width: Constants.width, alignment: .topLeading)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.vertical, Constants.padding)
      .background(appearance == .dark ? Color.black : Color.white)
      .environment(\.colorScheme, appearance == .dark ? .dark : .light)
      .environment(\.dynamicTypeSize, appearance == .accessibility ? .accessibility3 : .large)
      .environment(\.locale, Locale(identifier: "en_US")))
    renderer.scale = Constants.scale
    return try #require(renderer.uiImage)
  }
}

enum MarkdownRenderAppearance: String, CaseIterable, Sendable {
  case light, dark, accessibility
}

enum MarkdownInlineSample: String, CaseIterable, Sendable {
  case plain, bold, italic, nested, strike, hardBreak, softBreak, entities
  case code, paddedCode, spacesOnlyCode, escapedSyntax, entityLineBreaks, link
  case complexNested, deepNested, heading

  var source: String {
    switch self {
    case .plain: "Hello world"
    case .bold: "Hello **world**"
    case .italic: "Hello *world*"
    case .nested: "**bold *both* bold**"
    case .strike: "Hello ~~world~~"
    case .hardBreak: "foo\\\nbar"
    case .softBreak: "foo\nbar"
    case .entities: "&copy; &nbsp; &amp;"
    case .code: "`a*b`"
    case .paddedCode: "` a`"
    case .spacesOnlyCode: "`  `"
    case .escapedSyntax: ##"\# heading \*\*literal\*\* \[name\]"##
    case .entityLineBreaks: "foo&#10;&#10;bar"
    case .complexNested: "**Gomphocarpus (*Gomphocarpus physocarpus*, syn.\n*Asclepias physocarpa*)**"
    case .deepNested: "*foo **bar *baz* bim** bop*"
    case .heading: "# Heading"
    case .link: "[Site](https://example.com/path?q=one&next=two)"
    }
  }

  @MainActor var expected: Text {
    switch self {
    case .plain: Text("Hello world")
    case .bold: Text("Hello \(Text("world").bold())")
    case .italic: Text("Hello \(Text("world").italic())")
    case .nested: Text("bold \(Text("both").italic()) bold").bold()
    case .strike: Text("Hello \(Text("world").strikethrough())")
    case .hardBreak, .softBreak: Text("foo\nbar")
    case .entities: Text("© \u{a0} &")
    case .code: Text("a*b").monospaced()
    case .paddedCode: Text(" a").monospaced()
    case .spacesOnlyCode: Text("  ").monospaced()
    case .escapedSyntax: Text(verbatim: "# heading **literal** [name]")
    case .entityLineBreaks: Text("foo\n\nbar")
    case .complexNested: Text("Gomphocarpus (\(Text("Gomphocarpus physocarpus").italic()), syn.\n\(Text("Asclepias physocarpa").italic()))").bold()
    case .deepNested: Text("foo \(Text("bar baz bim").bold()) bop").italic()
    case .heading: Text("Heading").font(.title.bold())
    case .link: Text(linkLabel())
    }
  }
}

private extension MarkdownInlineSample {
  @MainActor private func linkLabel() -> AttributedString {
    var value = AttributedString("Site")
    value.link = URL(string: "https://example.com/path?q=one&next=two")
    return value
  }
}

private enum Constants {
  static let width: CGFloat = 320
  static let padding: CGFloat = 1
  static let scale: CGFloat = 2
}
