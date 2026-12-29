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
}
