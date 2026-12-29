@testable import CommunityEditorFeature
import Foundation
@testable import LinkEditorFeature
import Testing

@MainActor
struct SharedLinkEditorTests {
  @Test func applyingSharedEditorUpdatesTheOriginalSelectionAndClosesTheDialog() throws {
    let editor = makeEditor("hello")
    editor.model.setSelection(NSRange(location: 0, length: 5))
    editor.model.editLink()
    let dialog = try #require(editor.model.linkEditor)
    dialog.updateAddress("example.org/path")
    dialog.apply()
    #expect(editor.model.markdown == "[hello](https://example.org/path)")
    #expect(editor.model.linkEditor == nil)
    editor.model.detach()
  }

  @Test func cancellingSharedEditorKeepsThePostUnchanged() throws {
    let editor = makeEditor("[hello](https://example.org)")
    editor.model.setSelection(NSRange(location: 0, length: 5))
    editor.model.editLink()
    let dialog = try #require(editor.model.linkEditor)
    dialog.updateAddress("different.example.org")
    editor.model.cancelLinkEditing()
    #expect(editor.model.markdown == "[hello](https://example.org)")
    #expect(editor.model.linkEditor == nil)
    editor.model.detach()
  }

  @Test func lateLinkDismissalDoesNotCloseTheMediaPicker() {
    let editor = makeEditor("hello")
    defer { editor.model.detach() }
    editor.model.editLink()
    #expect(editor.model.linkEditor != nil)
    editor.model.mediaPicker = .files
    editor.model.cancelLinkEditing()
    #expect(editor.model.mediaPicker == .files)
    #expect(editor.model.linkEditor == nil)
    editor.model.editLink()
    editor.model.mediaPicker = nil
    #expect(editor.model.linkEditor != nil)
  }

  @Test func markdownLinkStillUsesTheSelectedTextAfterRichLinkCancellation() {
    let editor = makeEditor("hello")
    defer { editor.model.detach() }
    editor.model.editLink()
    editor.model.cancelLinkEditing()
    editor.model.mode = .source
    editor.model.sourceSelection = NSRange(location: 0, length: 5)
    editor.model.promptForSourceLink()
    editor.model.linkAddress = "https://example.org"
    #expect(editor.model.canSaveLink)
    editor.model.insertSourceLink()
    #expect(editor.model.markdown == "[hello](https://example.org)")
    #expect(editor.model.sourceLinkRange == nil)
  }
}
