@testable import CommunityEditorFeature
import CommunityProfileService
import CommunityService
import CustomDump
import Dependencies
import Foundation
import Testing
import UIKit
import UniformTypeIdentifiers

@Suite(.serialized) @MainActor struct EditorClipboardSimplificationTests {
  @Test func formattedCopyKeepsLinkAndReadableMentionWithoutPrivateMetadata() throws {
    try preservingPasteboard {
      let editor = try mountedEditor("")
      defer { editor.close() }
      let author = CommunityPost.Owner(id: 7, accessHash: "test", nickname: "Mira")
      editor.model.loadRichText(.init(
        markdown: "[**Hello**](https://example.org) ![](friendly://entity?id=1)",
        entities: ["1": .mention(author)]
      ))
      editor.view.selectedRange = NSRange(location: 0, length: editor.view.textStorage.length)
      editor.view.copy(nil)
      let exported = try nativeRichText()
      #expect(exported.string == "Hello @Mira")
      let attributes = exported.attributes(at: 0, effectiveRange: nil)
      #expect(EditorLink.url(from: attributes[.link])?.host == "example.org")
      #expect(EditorTextAttributes.formatBits(in: attributes) == EditorTextFormat.bold.rawValue)
      #expect(!exported.containsEditorAttachment)
    }
  }

  @Test func composingTextOverSelectionPreservesMarkedRangeAndDraft() throws {
    let editor = try mountedEditor("First 👋")
    defer { editor.close() }
    let coordinator = PhotoTextView.Coordinator(editor.model)
    editor.view.delegate = coordinator
    editor.view.selectedRange = NSRange(location: 6, length: 2)
    editor.view.setMarkedText("あした", selectedRange: NSRange(location: 0, length: 2))
    #expect(editor.view.markedTextRange != nil)
    editor.view.setMarkedText("明日", selectedRange: NSRange(location: 2, length: 0))
    editor.view.unmarkText()
    #expect(editor.view.text == "First 明日")
    #expect(editor.model.markdown == editor.view.text)
    withExtendedLifetime(coordinator) {}
  }

  @Test(arguments: [
    "![photo](https://example.org/image.png)",
    "~~~swift\nprint(42)\n~~~",
    "<audio src='https://example.org/audio.mp3' controls></audio>",
    "<video src='https://example.org/video.mp4' controls></video>",
    "<https://youtu.be/aqz-KE-bpKQ>",
  ])
  func mixedPasteSeparatesOnlyTheBlockEdge(_ source: String) throws {
    let editor = makeEditor("A👋B")
    editor.model.setSelection(NSRange(location: 1, length: 2))
    let range = try #require(editor.view.selectedTextRange)
    let block = PhotoMarkdownCodec.decode(source)
      .attributedSubstring(from: NSRange(location: 0, length: 1))
    let word = NSAttributedString(string: "word")
    let newline = NSAttributedString(string: "\n")
    func paste(_ parts: [NSAttributedString]) -> String {
      editor.view.photoClipboard.textPasteConfigurationSupporting(
        editor.view, combineItemAttributedStrings: parts, for: range
      ).string
    }
    #expect(paste([block, newline, word]) == "\n\u{fffc}\nword")
    #expect(paste([word, newline, block]) == "word\n\u{fffc}\n")
    #expect(paste([word, block, word]) == "word\n\u{fffc}\nword")
    #expect(paste([block, block]) == "\n\u{fffc}\n\u{fffc}\n")
    #expect(paste([newline, block, newline]) == "\n\u{fffc}\n")
  }

  @Test(arguments: [
    "![cat](https://example.org/cat.jpg)",
    "<audio src=\"https://example.org/file.mp3?x=1&amp;y=2\" controls></audio>",
    "<video src=\"https://example.org/movie.mp4\" controls></video>",
    "<https://youtu.be/aqz-KE-bpKQ>",
    "~~~swift\nprint(42)\n~~~",
  ], [false, true])
  func nativeCutAndPasteInMiddleOfPost(block: String, withText: Bool) async throws {
    let source = "Left **Привет** 👋\n\n" + block + "\n\n[link](https://example.org) right"
    let editor = try mountedEditor(source)
    defer { editor.close() }
    let before = PhotoMarkdownCodec.encode(editor.view.textStorage)
    let selected = (editor.view.textStorage.string as NSString).range(of: "\u{fffc}")
    try await cutAndPaste(editor, range: withText ? nil : selected)
    expectNoDifference(PhotoMarkdownCodec.encode(editor.view.textStorage), before)
  }

  @Test(arguments: [EditorMediaFile.Kind.video, .audio])
  func nativeCutAndPasteResumesPendingUpload(kind: EditorMediaFile.Kind) async throws {
    let file = EditorMediaFile(id: UUID(), kind: kind)
    let remote = try #require(URL(string: "https://example.org/media"))
    let source = "Left before\n\n" + file.placeholder + "\n\nafter right"
    let (gate, signal) = AsyncStream<Void>.makeStream()
    defer { signal.finish() }
    let editor = try withDependencies {
      $0[EditorMediaService.self].upload = { item, _, _ in
        #expect(item == file)
        try Task.checkCancellation()
        for await _ in gate { break }
        try Task.checkCancellation()
        return EditorUploadedMedia(url: remote)
      }
    } operation: { try mountedEditor(source) }
    defer { editor.close() }
    editor.model.start(session: .init(accountID: 7, token: "test", sessionID: "current"))
    try await cutAndPaste(editor)
    #expect(!editor.model.canPublish)
    #expect(editor.model.pendingMedia.map(\.file) == [file])
    signal.finish()
    for _ in 0..<100 where !editor.model.canPublish {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(editor.model.canPublish)
    #expect(editor.model.markdown == source.replacingOccurrences(
      of: EditorMediaFile.prefix + file.id.uuidString, with: remote.absoluteString))
  }

  @Test func nativeCutAndPasteKeepsPendingPhotoIdentity() async throws {
    let id = UUID()
    let url = PhotoAttachment.localURL(id)
    let editor = try mountedEditor("Left before\n\n![pending](\(url))\n\nafter right")
    defer { editor.close() }
    try await cutAndPaste(editor)
    let text = editor.view.textStorage
    let range = (text.string as NSString).range(of: "\u{fffc}")
    try #require(range.location != NSNotFound)
    let photo = try #require(
      text.attribute(.attachment, at: range.location, effectiveRange: nil) as? PhotoAttachment)
    #expect(photo.sourceID == id)
    #expect(photo.sourceURL == url)
    #expect(photo.alt == "pending")
    #expect(!photo.ready)
    #expect(!editor.model.canPublish)
  }

  @Test func nativeCutAndPasteKeepsMixedAttachmentsAndRecipient() async throws {
    let friend = CommunityPost.Owner(id: 7, accessHash: "test", nickname: "Мира")
    let editor = try withDependencies {
      $0[CommunityProfileService.self].mentionCandidates = { _ in [friend] }
    } operation: { try mountedEditor("") }
    defer { editor.close() }
    let source = """
      Left **hello** ![](friendly://entity?id=0)

      ![cat](https://example.org/cat.jpg)

      ~~~swift
      print(42)
      ~~~

      <audio src="https://example.org/a.mp3" controls></audio>

      <video src="https://example.org/v.mp4" controls></video>

      <https://youtu.be/aqz-KE-bpKQ>

      end right
      """
    editor.model.loadRichText(.init(markdown: source, entities: ["0": .mention(friend)]))
    editor.model.start(session: .init(accountID: 1, token: "test", sessionID: "test"))
    let before = editor.view.textStorage.editorPlainText
    try await cutAndPaste(editor)
    expectNoDifference(editor.view.textStorage.editorPlainText, before)
    #expect(editor.model.mentionedUsers == [friend])
    #expect(editor.model.markdown.contains("![cat](https://example.org/cat.jpg)"))
  }

  @Test(arguments: ["**Bold**", "*Italic*", "~~Strike~~", "`Code`", "[Link](https://example.com)"])
  func textCopyKeepsNativeFormattingAndLinks(source: String) throws {
    try preservingPasteboard {
      let editor = try mountedEditor(source)
      defer { editor.close() }
      editor.view.copy(nil)
      let copied = try nativeRichText()
      expectNoDifference(copied.string, editor.model.text.string)
      let original = editor.model.text.attributes(at: 0, effectiveRange: nil)
      let restored = copied.attributes(at: 0, effectiveRange: nil)
      expectNoDifference(EditorTextAttributes.formatBits(in: restored), EditorTextAttributes.formatBits(in: original))
      expectNoDifference(EditorLink.url(from: restored[.link]), EditorLink.url(from: original[.link]))
    }
  }

  @Test func nativeTextCutCanUndoAndKeepRichClipboard() throws {
    try preservingPasteboard {
      let source = "[**Label**](https://example.com)"
      let editor = try mountedEditor(source)
      defer { editor.close() }
      editor.view.cut(nil)
      expectNoDifference(editor.view.text, "")
      expectNoDifference(PhotoMarkdownCodec.encode(try nativeRichText()), source)
      let history = try #require(editor.view.undoManager)
      #expect(history.canUndo)
      history.undo()
      editor.model.refresh()
      expectNoDifference(editor.model.markdown, source)
    }
  }

  @Test func copyingTextBesidePhotoKeepsOnlySelectedText() throws {
    try preservingPasteboard {
      let editor = try mountedEditor("**Before**\n\n![](https://example.com/photo.jpg)\n\nAfter")
      defer { editor.close() }
      editor.view.selectedRange = NSRange(location: 0, length: 6)
      editor.view.copy(nil)
      expectNoDifference(PhotoMarkdownCodec.encode(try nativeRichText()), "**Before**")
    }
  }

  @Test func mixedPhotoCopyKeepsURLAndNeighboringFormatting() throws {
    try preservingPasteboard {
      let url = try #require(URL(string: "https://example.com/photo.jpg"))
      let editor = try mountedEditor("**Before**\n\n![cat](\(url))\n\nAfter")
      defer { editor.close() }
      let captured = try #require(editor.view.photoClipboard.captureSelection())
      editor.view.copy(nil)
      let data = try #require(UIPasteboard.general.data(forPasteboardType: PhotoFragment.typeIdentifier))
      let copied = try #require(JSONDecoder().decode(PhotoFragment.self, from: data).attributedText())
      expectNoDifference(PhotoMarkdownCodec.encode(copied), PhotoMarkdownCodec.encode(captured))
      var copiedPhotos: [PhotoAttachment] = []
      EditorTextRuns.enumerate(copied) { attributes, _ in
        if let photo = attributes[.attachment] as? PhotoAttachment { copiedPhotos.append(photo) }
      }
      expectNoDifference(copiedPhotos.map(\.sourceURL), [url])
      #expect(copiedPhotos.allSatisfy { $0.ready })
    }
  }

  @Test func inheritedAttachmentAttributeOnPlainTextDoesNotCreatePhotoRuns() throws {
    let editor = makeEditor("Text")
    let photo = PhotoAttachment(id: UUID(), preview: PhotoImagePreview.placeholder(maximumPixels: 1))
    editor.view.textStorage.addAttribute(.attachment, value: photo,
      range: NSRange(location: 0, length: editor.view.textStorage.length))
    editor.view.selectedRange = NSRange(location: 0, length: editor.view.textStorage.length)
    let captured = try #require(editor.view.photoClipboard.captureSelection())
    let restored = try #require(PhotoFragment(captured).attributedText())
    expectNoDifference(restored.string, "Text")
    #expect(restored.attribute(.attachment, at: 0, effectiveRange: nil) == nil)
  }

  @Test(arguments: 0..<16)
  func ownFragmentReconstructsMixedFormatsAndLinksAtCurrentBodySize(mask: Int) throws {
    let source = nativeRichTextWithDifferentFontSize(mask: mask)
    let data = try source.data(from: NSRange(location: 0, length: source.length),
      documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
    let native = try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtfd],
      documentAttributes: nil)
    let fragmentData = try #require(PhotoFragment(native).encodedData(maximumBytes: PhotoFragment.maximumEncodedBytes))
    let fragment = try JSONDecoder().decode(PhotoFragment.self, from: fragmentData)
    let combined = try #require(fragment.attributedText())
    expectNoDifference(combined.string, source.string)
    for location in [0, combined.length - 1] {
      let original = source.attributes(at: location, effectiveRange: nil)
      let attributes = combined.attributes(at: location, effectiveRange: nil)
      let bits = EditorTextAttributes.formatBits(in: original)
      expectNoDifference(EditorTextAttributes.formatBits(in: attributes), bits)
      expectNoDifference(EditorLink.url(from: attributes[.link]), EditorLink.url(from: original[.link]))
      let font = try #require(attributes[.font] as? UIFont)
      let expected = try #require(EditorTextAttributes.make(formatBits: bits)[.font] as? UIFont)
      expectNoDifference(font.pointSize, expected.pointSize)
      #expect((attributes[.foregroundColor] as? UIColor)?.isEqual(UIColor.label) == true)
    }
  }
}

private extension EditorClipboardSimplificationTests {
  private func cutAndPaste(_ editor: ClipboardEditor, range: NSRange? = nil) async throws {
    let providers = UIPasteboard.general.itemProviders
    defer { UIPasteboard.general.setItemProviders(providers, localOnly: true, expirationDate: nil) }
    let view = editor.view
    let original = view.textStorage.string
    let start = "Left ".utf16.count
    let end = view.textStorage.length - " right".utf16.count
    let selected = range ?? NSRange(location: start, length: end - start)
    try #require(selected.location != NSNotFound)
    try #require((original as NSString).substring(with: selected).contains("\u{fffc}"))
    view.selectedRange = selected
    view.cut(nil)
    editor.model.refresh()
    try #require(view.textStorage.string == (original as NSString).replacingCharacters(
      in: selected, with: ""))
    view.paste(nil)
    for _ in 0..<100 {
      if view.textStorage.length > original.utf16.count - selected.length { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    editor.model.refresh()
    expectNoDifference(view.textStorage.string, original)
  }

  private func nativeRichTextWithDifferentFontSize(mask: Int) -> NSAttributedString {
    let result = NSMutableAttributedString(string: "")
    for (index, entry) in [("Linked", mask), (" plain", 0)].enumerated() {
      let (text, bits) = entry
      var attributes = EditorTextAttributes.make(formatBits: bits)
      if let font = attributes[.font] as? UIFont {
        attributes[.font] = UIFont(descriptor: font.fontDescriptor, size: 7)
      }
      if index == 0 { attributes[.link] = URL(string: "https://example.com") }
      result.append(NSAttributedString(string: text, attributes: attributes))
    }
    return result
  }

  private func mountedEditor(_ source: String) throws -> ClipboardEditor {
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let keyWindow = scene.windows.first { $0.isKeyWindow }
    let window = try #require(keyWindow)
    let editor = withDependencies { $0[EditorPhotoService.self] = .testValue } operation: { makeEditor(source) }
    editor.view.allowsEditingTextAttributes = true
    editor.view.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
    window.addSubview(editor.view)
    editor.view.layoutIfNeeded()
    #expect(editor.view.becomeFirstResponder())
    editor.view.selectedRange = NSRange(location: 0, length: editor.view.textStorage.length)
    return ClipboardEditor(model: editor.model, view: editor.view)
  }

  private func preservingPasteboard(_ operation: () throws -> Void) rethrows {
    let providers = UIPasteboard.general.itemProviders
    defer { UIPasteboard.general.setItemProviders(providers, localOnly: false, expirationDate: nil) }
    try operation()
  }

  private func nativeRichText() throws -> NSAttributedString {
    for (type, format) in [
      (UTType.flatRTFD.identifier, NSAttributedString.DocumentType.rtfd),
      (UTType.rtf.identifier, NSAttributedString.DocumentType.rtf)
    ] {
      if let data = UIPasteboard.general.data(forPasteboardType: type) {
        return try NSAttributedString(data: data, options: [.documentType: format], documentAttributes: nil)
      }
    }
    Issue.record("Native copy did not expose a rich text representation")
    throw CocoaError(.fileReadUnknown)
  }
}

@MainActor private struct ClipboardEditor {
  let model: CommunityEditorViewModel
  let view: PhotoTextArea

  func close() {
    model.detach()
    view.removeFromSuperview()
  }
}
