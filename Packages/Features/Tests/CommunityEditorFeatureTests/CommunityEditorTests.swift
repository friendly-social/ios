@testable import CommunityEditorFeature
@testable import CommunityMarkdownFeature
import CustomDump
import Foundation
@testable import LinkEditorFeature
import Testing
import UIKit

@MainActor struct CommunityEditorTests {
  @Test func mediaPromptKeepsSelectionAndDoesNotInsertInvalidLinks() throws {
    let editor = makeEditor("BeforeAfter")
    editor.model.setSelection(NSRange(location: 6, length: 0))
    editor.model.prompt(for: .audio)
    let prompt = try #require(editor.model.mediaPrompt)
    prompt.address = "file:///test.mp3"
    editor.model.insertMedia(prompt)
    #expect(editor.model.markdown == "BeforeAfter")
    prompt.address = "https://example.com/song.mp3"
    editor.model.setSelection(NSRange(location: 0, length: 0))
    editor.model.insertMedia(prompt)
    #expect(editor.model.mode == .editor)
    #expect(!editor.model.sourceOnly)
    let markup = try #require(prompt.markup)
    #expect(editor.model.markdown == "Before\n\n" + markup + "\n\nAfter")
  }

  @Test(arguments: [
    "![](https://example.org/photo.jpg)",
    "[site](https://example.org/example)",
    "![](friendly://entity?id=42)",
  ])
  func insertingMediaInsideDestinationDoesNotSplitTheLink(link: String) {
    let source = "Привет 👋\n" + link + "\n\nAfter"
    let editor = makeEditor(source)
    let caret = ("Привет 👋\n" + link).utf16.count - 1
    let markup = "<audio src='https://example.com/file.m4a' controls></audio>"
    editor.model.insertBlock(.media(markup), at: NSRange(location: caret, length: 0), source: true)
    #expect(editor.model.markdown.hasPrefix("Привет 👋\n" + link + "\n\n" + markup))
  }

  @Test func insertingAudioFromInsideCodeKeepsItPlayable() throws {
    let code = "```swift\nlet number = 5\n```"
    let editor = makeEditor(code)
    let media = "<audio src='https://example.com/file.m4a' controls></audio>"
    editor.model.insertBlock(.media(media), at: NSRange(location: 12, length: 0), source: true)
    #expect(editor.model.markdown.hasPrefix(code + "\n\n" + media))
  }

  @Test func codeBlockPreservesSelectionAndSurroundingMarkup() {
    let editor = makeEditor("**Before** word after")
    let range = NSRange(location: 7, length: 4)
    editor.model.insertBlock(.code, at: range, source: false)
    #expect(editor.model.markdown.contains("```\nword\n```"))
    #expect(editor.model.markdown.hasPrefix("**Before**"))
    #expect(editor.model.markdown.hasSuffix(" after"))
    #expect(!editor.model.sourceOnly)
  }

  @Test(arguments: 0..<32)
  func styleCombinationsStayConsistentDuringTyping(mask: Int) {
    let editor = makeEditor("")
    for format in CommunityEditorViewModel.Format.allCases where mask & format.rawValue != 0 {
      editor.model.toggle(format)
    }
    editor.view.insertText("typed")
    editor.model.refresh()
    editor.model.selectionChanged()
    for format in CommunityEditorViewModel.Format.allCases {
      #expect(editor.model.state(for: format) == (mask & format.rawValue != 0 ? .on : .off))
    }
  }

  @Test func closingEditorClearsUndoForNextOpening() {
    let editor = makeEditor("hello")
    editor.model.setSelection(NSRange(location: 0, length: 5))
    editor.model.toggle(.bold)
    #expect(editor.model.canUndo)
    editor.model.detach()
    #expect(!editor.model.canUndo && !editor.model.canRedo)
  }

  @Test func tappingLinkEditsItsWholeFormattedLabel() throws {
    let editor = makeEditor("Before [**hello** world](https://example.com) after")
    editor.model.setSelection(NSRange(location: 7, length: 0))
    editor.model.editLink()
    let dialog = try #require(editor.model.linkEditor)
    expectNoDifference(dialog.contextMessage, "hello world")
    editor.model.setSelection(NSRange(location: editor.model.text.length, length: 0))
    dialog.updateAddress("https://getfriend.ly")
    dialog.apply()
    for index in 7..<18 {
      let value = editor.model.text.attribute(.link, at: index, effectiveRange: nil)
      expectNoDifference(EditorLink.url(from: value), URL(string: "https://getfriend.ly"))
    }
    expectNoDifference(editor.model.text.string, "Before hello world after")
  }

  @Test func removingLinkPreservesFormattingAndUndo() throws {
    let editor = makeEditor("[**hello**](https://example.com)")
    editor.model.setSelection(NSRange(location: 5, length: 0))
    editor.model.editLink()
    let dialog = try #require(editor.model.linkEditor)
    dialog.remove()
    expectNoDifference(editor.model.markdown, "**hello**")
    editor.model.undo()
    expectNoDifference(editor.model.markdown, "[**hello**](https://example.com)")
    editor.model.redo()
    expectNoDifference(editor.model.markdown, "**hello**")
  }

  @Test func repeatedURLUsesSelectedOccurrence() throws {
    let editor = makeEditor("[first](https://example.com) [second](https://example.com)")
    editor.model.setSelection(NSRange(location: 7, length: 0))
    editor.model.editLink()
    let dialog = try #require(editor.model.linkEditor)
    dialog.remove()
    expectNoDifference(editor.model.markdown, "[first](https://example.com) second")
  }

  @Test func appliedLinkDoesNotLeakIntoTyping() throws {
    let editor = makeEditor("hello")
    editor.model.setSelection(NSRange(location: 0, length: 5))
    editor.model.editLink()
    let dialog = try #require(editor.model.linkEditor)
    dialog.updateAddress("https://example.com")
    dialog.apply()
    #expect(editor.view.typingAttributes[.link] == nil)
    #expect(editor.model.selection == NSRange(location: 5, length: 0))
  }

  @Test func linkButtonIsSelectedAtBothEdges() {
    let editor = makeEditor("before [hello](https://example.com) after")
    for location in [7, 12] {
      editor.model.setSelection(NSRange(location: location, length: 0))
      #expect(editor.model.isLinkSelected)
    }
  }

  @Test func untouchedSourceIsByteForBytePreserved() {
    for source in ["__bold__", "| a | b |\n|---|---|\n| x | y |", "![alt](https://example.com/a.png)"] {
      let editor = makeEditor(source)
      expectNoDifference(editor.model.markdown, source)
    }
  }

  @Test func selectionFormatsOnlySelectedText() {
    let editor = makeEditor("Hello world")
    editor.model.setSelection(NSRange(location: 0, length: 5))
    editor.model.toggle(.bold)
    expectNoDifference(editor.model.markdown, "**Hello** world")
    #expect(editor.model.state(for: .bold) == .on)
    editor.model.toggle(.bold)
    expectNoDifference(editor.model.markdown, "Hello world")
  }

  @Test func mixedSelectionTurnsEntireRangeOn() {
    let editor = makeEditor("**Hello** world")
    editor.model.setSelection(NSRange(location: 0, length: 11))
    #expect(editor.model.state(for: .bold) == .mixed)
    editor.model.toggle(.bold)
    #expect(editor.model.state(for: .bold) == .on)
  }

  @Test func limitCountsSerializedUTF16() {
    let editor = makeEditor(String(repeating: "😀", count: 5120))
    expectNoDifference(editor.model.utf16Count, 10_240)
    #expect(editor.model.canPublish)
    editor.model.setSelection(NSRange(location: 0, length: 10_240))
    editor.model.toggle(.bold)
    expectNoDifference(editor.model.utf16Count, 10_244)
    #expect(!editor.model.canPublish)
  }

  @Test func characterLimitMatchesBackendBoundary() {
    #expect(CommunityEditorViewModel.isPublishable(String(repeating: "a", count: 4097)))
    #expect(CommunityEditorViewModel.isPublishable(String(repeating: "a", count: 10_240)))
    #expect(!CommunityEditorViewModel.isPublishable(String(repeating: "a", count: 10_241)))
  }

  @Test func characterCounterAppearsAtTenThousandUTF16Units() {
    let textBelowThreshold = String(repeating: "🙂", count: 4_999) + "a"
    let model = CommunityEditorViewModel(source: textBelowThreshold)
    #expect(!model.showsCharacterCount)
    model.loadSource(textBelowThreshold + "a")
    #expect(model.showsCharacterCount)
    #expect(model.canPublish)
  }

  @Test func formattingSupportsUndoRedo() {
    let editor = makeEditor("Hello")
    editor.model.setSelection(NSRange(location: 0, length: 5))
    editor.model.toggle(.bold)
    editor.model.undo()
    expectNoDifference(editor.model.markdown, "Hello")
    editor.model.redo()
    expectNoDifference(editor.model.markdown, "**Hello**")
  }

  @Test func linkWithoutSelectionInsertsEditableLabel() throws {
    let editor = makeEditor("")
    editor.model.editLink()
    let dialog = try #require(editor.model.linkEditor)
    dialog.updateAddress("https://example.com")
    dialog.apply()
    expectNoDifference(editor.model.text.string, "https://example.com")
    #expect(editor.view.typingAttributes[.link] == nil)
  }
}

@MainActor func makeEditor(_ source: String) -> (model: CommunityEditorViewModel, view: PhotoTextArea) {
  let model = CommunityEditorViewModel(source: source)
  let view = PhotoTextArea(frame: .zero, textContainer: nil)
  model.history.groupsByEvent = false
  model.attach(view)
  return (model, view)
}

@MainActor struct QuoteEditorTests {
  @Test func quoteTogglesCurrentParagraphAndPreservesInlineStyles() {
    let editor = makeEditor("Intro\n**Meet** at [nine](https://example.com)\nAfter")
    let model = editor.model
    model.setSelection(NSRange(location: 9, length: 0))
    let original = model.markdown
    model.toggle(.quote)
    #expect(model.state(for: .quote) == .on)
    #expect(model.markdown == "Intro\n> **Meet** at [nine](https://example.com)\n\nAfter")
    let restored = makeEditor(model.markdown)
    #expect(!restored.model.sourceOnly)
    #expect(restored.model.text.string == model.text.string)
    #expect(PhotoMarkdownCodec.encode(restored.model.text) == model.markdown)
    model.undo()
    #expect(model.markdown == original)
    model.redo()
    model.toggle(.quote)
    #expect(model.markdown == original)
  }

  @Test func editorShowsQuoteBarAlongsideWrappedParagraph() throws {
    let editor = makeEditor("> Meet at nine and bring coffee")
    let view = editor.view
    #expect(view.textLayoutManager != nil)
    view.frame = CGRect(x: 0, y: 0, width: 145, height: 220)
    view.layoutIfNeeded()
    let bar = try #require(view.subviews.first { $0.frame.width == MarkdownQuoteStyle.width })
    #expect(bar.frame.height > UIFont.preferredFont(forTextStyle: .body).lineHeight)
    editor.model.setSelection(NSRange(location: 2, length: 0))
    editor.model.toggle(.quote)
    view.layoutIfNeeded()
    #expect(bar.superview == nil)
  }

  @Test func quotedSelectionIncludesWholeLines() {
    let editor = makeEditor("First\nSecond\nThird")
    let model = editor.model
    model.setSelection(NSRange(location: 3, length: 6))
    model.toggle(.quote)
    #expect(model.markdown == "> First\n> Second\n\nThird")
    model.clearFormatting()
    #expect(model.markdown == "First\nSecond\nThird")
  }

  @Test func quoteOnEmptyLineKeepsTextEditable() {
    let editor = makeEditor("")
    editor.model.toggle(.quote)
    editor.view.insertText("Meet at nine.")
    editor.model.refresh()
    #expect(editor.model.markdown == "> Meet at nine\\.")
    let restored = makeEditor(editor.model.markdown)
    #expect(restored.model.text.string == "Meet at nine.")
    #expect(restored.model.mode == .editor)
  }

  @Test func quotePreservesCodeAttachment() {
    let editor = makeEditor("First\n\n~~~swift\nlet a = 1\n~~~\n\nLast")
    editor.model.setSelection(NSRange(location: 0, length: editor.model.text.length))
    editor.model.toggle(.quote)
    #expect(editor.model.markdown.contains("```swift\nlet a = 1\n```"))
    #expect(editor.model.markdown.hasSuffix("> Last"))
    #expect(!PhotoMarkdownCodec.requiresSourceEditing(editor.model.markdown))
  }

  @Test func complexQuotesKeepSourceForLosslessEditing() {
    for input in ["> > nested", "> - list", "> ![pic](https://example.org/p.jpg)"] {
      #expect(PhotoMarkdownCodec.requiresSourceEditing(input))
    }
  }
}

@MainActor struct MediaEditorTests {
  @Test(arguments: [
    "<audio src=\"https://example.com/a.mp3?x=1&amp;y=2\" controls></audio>",
    "<video src=\"https://example.com/v.mp4\" controls></video>",
    "<https://youtu.be/aqz-KE-bpKQ>",
    "[Watch](https://www.youtube.com/watch?v=aqz-KE-bpKQ)",
  ])
  func editableMediaRoundTrip(_ markup: String) throws {
    let source = "**Привет 👋**\n\n" + markup + "\n\nAfter"
    let editor = makeEditor(source)
    #expect(!editor.model.sourceOnly)
    let block = try #require(media(in: editor.model.text).first)
    #expect(block.markdown == markup)
    #expect(PhotoMarkdownCodec.encode(editor.model.text) == source)
    let data = try #require(PhotoFragment(editor.model.text).encodedData(maximumBytes: 8192))
    let fragment = try JSONDecoder().decode(PhotoFragment.self, from: data)
    let restored = try #require(fragment.attributedText())
    let copy = try #require(media(in: restored).first)
    #expect(copy !== block)
    #expect(copy.media == block.media)
    #expect(PhotoMarkdownCodec.encode(restored) == source)
  }

  @Test func mixedDraftRestoresOriginalCaretAndParagraphs() throws {
    let editor = makeEditor("First")
    let model = editor.model
    model.setSelection(NSRange(location: model.text.length, length: 0))
    for address in ["https://example.org/a.mp3", "https://example.org/b.mp3"] {
      model.prompt(for: .audio)
      let prompt = try #require(model.mediaPrompt)
      prompt.address = address
      model.insertMedia(prompt)
    }
    editor.view.insertText("After")
    model.refresh()
    let caret = model.text.length - 2
    let restored = makeEditor(model.markdown)
    restored.model.restoreCursor(caret)
    #expect(restored.model.text.string == "First\n\u{fffc}\n\u{fffc}\nAfter")
    #expect(restored.model.text.string == model.text.string)
    #expect(restored.model.selection.location == restored.model.text.length - 2)
    #expect(PhotoMarkdownCodec.encode(restored.model.text) == model.markdown)
  }

  @Test func mediaPlayerJoinsAndLeavesEditorControllerHierarchy() throws {
    let block = try #require(MediaAttachment(
      markdown: "<audio src='https://example.org/audio.mp3' controls></audio>"))
    let scene = try #require(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    let host = UIViewController()
    window.rootViewController = host
    window.isHidden = false
    defer { window.isHidden = true }
    let box = block.blockView
    box.frame = CGRect(x: 0, y: 0, width: 260, height: block.height(for: 260))
    host.view.addSubview(box)
    box.layoutIfNeeded()
    let player = try #require(host.children.first)
    #expect(player.view.isDescendant(of: box))
    #expect(player.view.frame.minY == 0)
    #expect(player.view.frame.height > 0)
    #expect(box.interactions.contains { $0 is UIDragInteraction })
    box.removeFromSuperview()
    #expect(host.children.isEmpty)
    host.view.addSubview(box)
    #expect(host.children.count == 1)
    #expect(host.children.first === player)
  }

  @Test func insertMoveRemoveAndUndoMedia() throws {
    let editor = makeEditor("Hello 👋")
    let model = editor.model
    model.setSelection(NSRange(location: 0, length: model.text.length))
    model.prompt(for: .video)
    let prompt = try #require(model.mediaPrompt)
    prompt.address = "https://example.com/movie.mp4"
    model.insertMedia(prompt)
    let block = try #require(media(in: model.text).first)
    #expect(model.mode == .editor)
    #expect(model.text.string == "Hello 👋\n\u{fffc}\n")
    #expect(model.selection.location == model.text.length)
    model.undo()
    #expect(model.markdown == "Hello 👋")
    model.redo()
    model.moveBlock(block, to: 0)
    #expect(model.markdown == block.markdown + "\n\nHello 👋\n")
    model.setSelection(NSRange(location: 1, length: 0))
    editor.view.deleteBackward()
    model.refresh()
    #expect(!model.markdown.contains("movie.mp4"))
    model.undo()
    #expect(media(in: model.text).first === block)
    model.undo()
    #expect(model.markdown.hasPrefix("Hello 👋"))
  }

  @Test func mediaBetweenPhotoAndCodeStaysEditable() throws {
    let editor = makeEditor("![test](https://example.org/a.png)\n\n```swift\nlet a = 0\n```")
    let model = editor.model
    model.setSelection(NSRange(location: 1, length: 0))
    model.prompt(for: .audio)
    let prompt = try #require(model.mediaPrompt)
    prompt.address = "https://example.com/example.m4a"
    model.insertMedia(prompt)
    let restored = makeEditor(model.markdown)
    #expect(!restored.model.sourceOnly)
    #expect(media(in: restored.model.text).count == 1)
    #expect(restored.model.text.string.filter { $0 == "\u{fffc}" }.count == 3)
    #expect(restored.model.markdown.contains("let a = 0"))
  }

  @Test func explicitMarkdownModeRemainsSelected() throws {
    let editor = makeEditor("Intro")
    editor.model.mode = .source
    editor.model.prompt(for: .video)
    let prompt = try #require(editor.model.mediaPrompt)
    prompt.address = "https://youtu.be/aqz-KE-bpKQ"
    editor.model.insertMedia(prompt)
    #expect(editor.model.mode == .source)
    #expect(!editor.model.sourceOnly)
    #expect(media(in: editor.model.text).count == 1)
  }

  @Test(arguments: [
    "<video src='file:///private/a.mp4'></video>",
    "<audio src='https://example.org/a'>invalid</audio>",
    "<script>alert(1)</script>",
  ])
  func unsupportedHTMLRemainsInSource(_ markup: String) {
    #expect(PhotoMarkdownCodec.requiresSourceEditing(markup))
    #expect(MediaAttachment(markdown: markup) == nil)
  }
}

private extension MediaEditorTests {
  private func media(in text: NSAttributedString) -> [MediaAttachment] {
    var blocks: [MediaAttachment] = []
    EditorTextRuns.enumerate(text) { attributes, _ in
      if let block = attributes[.attachment] as? MediaAttachment { blocks.append(block) }
    }
    return blocks
  }
}

@MainActor struct CodeEditorTests {
  @Test func focusDoesNotRewriteCodeOrMarkDraftDirty() throws {
    let source = "~~~swift\nlet x = 1\n~~~"
    let editor = makeEditor(source)
    let block = try firstBlock(editor.model)
    block.began()
    #expect(editor.model.markdown == source)
    block.ended(original: block.code)
    #expect(editor.model.markdown == source)
    #expect(!editor.model.canUndo)
  }

  @Test func languageChangeRemainsUndoableAfterLeavingCode() throws {
    let editor = makeEditor("~~~swift\nlet x = 1\n~~~")
    let block = try firstBlock(editor.model)
    block.box.textViewDidBeginEditing(block.box.field)
    block.choose("python")
    block.box.textViewDidEndEditing(block.box.field)
    editor.model.undo()
    #expect(block.language == "swift")
    editor.model.redo()
    #expect(block.language == "python")
  }

  @Test func insertingCodeRestoresCursorBelowBlock() {
    let editor = makeEditor("Before")
    editor.model.restoreCursor(nil)
    editor.model.insertCodeBlock()
    let reopened = makeEditor(editor.model.markdown)
    reopened.model.restoreCursor(editor.model.selection.location)
    #expect(reopened.model.text.string == editor.model.text.string)
    #expect(reopened.model.selection.location == reopened.model.text.length)
  }

  @Test(arguments: [true, false])
  func mentionButtonKeepsSelectedText(source: Bool) {
    let editor = makeEditor("Hello")
    editor.model.mode = source ? .source : .editor
    let range = NSRange(location: 0, length: 5)
    editor.model.sourceSelection = range
    editor.model.setSelection(range)
    editor.model.insertMentionTrigger()
    #expect(editor.model.markdown == "Hello @")
  }

  @Test func insertsSelectionAndKeepsTypingInTextMode() throws {
    let editor = makeEditor("Before word after")
    editor.model.setSelection(NSRange(location: 7, length: 4))
    editor.model.insertCodeBlock()
    let block = try firstBlock(editor.model)
    #expect(block.code == "word")
    #expect(editor.model.mode == .editor)
    #expect(!editor.model.sourceOnly)
    #expect(editor.model.markdown.contains("Before \n" + block.markdown + "\n after"))
    editor.model.undo()
    #expect(editor.model.text.string == "Before word after")
    editor.model.redo()
    #expect(try firstBlock(editor.model).code == "word")
  }

  @Test func longCodeUpdatesDocumentAndHeight() throws {
    let editor = makeEditor("~~~swift\nlet a = 1\n~~~")
    let block = try firstBlock(editor.model)
    let height = block.box.height(for: 290)
    let newCode = String(repeating: "print(42)\n", count: 8)
    block.box.field.text = newCode
    block.box.textViewDidChange(block.box.field)
    #expect(block.box.height(for: 290) > height)
    #expect(editor.model.richText.markdown.contains(newCode))
    let restored = makeEditor(editor.model.markdown)
    let copy = try firstBlock(restored.model)
    #expect(copy.language == "swift")
    #expect(copy.code == newCode)
  }

  @Test func moveAndUndoKeepTheSameBlock() throws {
    let editor = makeEditor("First 👋\n\n~~~swift\nlet x = 1\n~~~\n\nLast")
    let block = try firstBlock(editor.model)
    let before = editor.model.text.string
    editor.model.moveBlock(block, to: 0)
    #expect(editor.model.blockRange(block)?.location == 0)
    #expect(editor.model.markdown.hasPrefix(block.markdown))
    #expect(editor.model.markdown.contains("First 👋"))
    editor.model.undo()
    #expect(editor.model.text.string == before)
    editor.model.redo()
    #expect(editor.model.blockRange(block)?.location == 0)
    editor.model.moveBlock(block, to: editor.model.text.length)
    #expect(editor.model.markdown.components(separatedBy: "let x = 1").count == 2)
    #expect(editor.model.markdown.hasSuffix(block.markdown + "\n"))
  }

  @Test func droppingOnSelfOrInsideEmojiIsANoOp() throws {
    let editor = makeEditor("👋\n\n~~~\na\n~~~")
    let block = try firstBlock(editor.model)
    let range = try #require(editor.model.blockRange(block))
    let before = editor.model.markdown
    for target in [1, range.location, NSMaxRange(range), editor.model.text.length + 1] {
      editor.model.moveBlock(block, to: target)
      #expect(editor.model.markdown == before)
    }
  }

  @Test func undoCodeAndChangeLanguage() throws {
    let editor = makeEditor("~~~swift\nold\n~~~")
    let block = try firstBlock(editor.model)
    block.code = "new"
    editor.model.codeChanged(block)
    editor.model.recordCode(block, previous: "old")
    editor.model.undo()
    #expect(block.code == "old")
    #expect(editor.model.markdown.contains("\nold\n"))
    editor.model.redo()
    #expect(block.code == "new")
    editor.model.changeLanguage(block, to: "kotlin")
    #expect(editor.model.markdown.hasPrefix("\u{60}\u{60}\u{60}kotlin"))
    editor.model.undo()
    #expect(block.language == "swift")
  }

  @Test(arguments: [true, false])
  func convertOrRemoveBlock(keep: Bool) throws {
    let editor = makeEditor("Top\n\n~~~\nhello\n~~~\n\nBottom")
    let block = try firstBlock(editor.model)
    editor.model.removeBlock(block, keepText: keep)
    #expect(editor.model.text.string.contains("hello") == keep)
    #expect(editor.model.blockRange(block) == nil)
    #expect(editor.model.markdown.hasPrefix("Top") && editor.model.markdown.hasSuffix("Bottom"))
    editor.model.undo()
    #expect(editor.model.blockRange(block) != nil)
  }

  @Test func clipboardPreservesCodeInAnIndependentAttachment() throws {
    let editor = makeEditor("~~~swift\nprint(42)\n~~~")
    let block = try firstBlock(editor.model)
    let data = try #require(PhotoFragment(editor.model.text).encodedData(maximumBytes: 8192))
    let fragment = try JSONDecoder().decode(PhotoFragment.self, from: data)
    let pasted = try #require(fragment.attributedText())
    let copy = try #require(
      pasted.attribute(.attachment, at: 0, effectiveRange: nil) as? CodeAttachment)
    #expect(copy !== block)
    #expect(copy.language == "swift")
    #expect(copy.code == "print(42)")
    #expect(pasted.editorPlainText.contains("print(42)"))
  }

  @Test func multipleBlocksPreserveLiteralFencesAndUnicode() throws {
    let ticks = String(repeating: "\u{60}", count: 3)
    let editor = makeEditor("~~~swift\n\(ticks)\n👨‍👩‍👧‍👦\n~~~\n\n~~~json\n{}\n~~~")
    let encoded = PhotoMarkdownCodec.encode(editor.model.text)
    let restored = makeEditor(encoded)
    #expect(!restored.model.sourceOnly)
    #expect(try firstBlock(restored.model).code == ticks + "\n👨‍👩‍👧‍👦")
    #expect(restored.model.plainText.contains("{}"))
  }

  @Test func clearStylesKeepsLinkAndCode() throws {
    let editor = makeEditor("[**Title**](https://example.org)\n\n~~~\nbody\n~~~")
    let block = try firstBlock(editor.model)
    editor.model.setSelection(NSRange(location: 0, length: editor.model.text.length))
    editor.model.clearFormatting()
    #expect(editor.model.markdown.contains("[Title](https://example.org)"))
    #expect(editor.model.blockRange(block) != nil)
  }

  @Test func sourceCommandsKeepSelectionAndUTF16Offsets() {
    let editor = makeEditor("hi 👋")
    editor.model.mode = .source
    editor.model.sourceSelection = NSRange(location: 3, length: 2)
    editor.model.applySourceCommand(.bold)
    #expect(editor.model.markdown == "hi **👋**")
    #expect(editor.model.consumeRequestedSourceCaret() == 7)
    editor.model.applySourceCommand(.heading)
    #expect(editor.model.markdown == "# hi **👋**")
    #expect(editor.model.consumeRequestedSourceCaret() == 9)
    editor.model.applySourceCommand(.heading)
    #expect(editor.model.markdown == "hi **👋**")
    #expect(editor.model.consumeRequestedSourceCaret() == 7)
  }

  @Test func emptyPairAndInvalidSelection() {
    let editor = makeEditor("")
    editor.model.mode = .source
    editor.model.applySourceCommand(.strike)
    #expect(editor.model.markdown == "~~~~")
    #expect(editor.model.consumeRequestedSourceCaret() == 2)
    editor.model.applySourceCommand(.bold, range: NSRange(location: NSNotFound, length: 0))
    #expect(editor.model.markdown == "~~~~")
  }

  @Test(arguments: [true, false])
  func mentionButtonSeparatesFromPreviousWord(source: Bool) {
    let editor = makeEditor("Привет")
    editor.model.mode = source ? .source : .editor
    editor.model.restoreCursor(nil)
    editor.model.insertMentionTrigger()
    #expect(editor.model.markdown == "Привет @")
    editor.model.insertMentionTrigger()
    #expect(editor.model.markdown == "Привет @")
  }
}

private extension CodeEditorTests {
  private func firstBlock(_ model: CommunityEditorViewModel) throws -> CodeAttachment {
    var block: CodeAttachment?
    EditorTextRuns.enumerate(model.text) { attributes, _ in
      if block == nil { block = attributes[.attachment] as? CodeAttachment }
    }
    return try #require(block)
  }
}
