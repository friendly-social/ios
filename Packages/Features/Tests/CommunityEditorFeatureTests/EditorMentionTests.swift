@testable import CommunityEditorFeature
import CommunityProfileService
import CommunityService
import Dependencies
import Foundation
import Testing
import UIKit

@MainActor struct EditorMentionTests {
  @Test(arguments: ["mail@example", "@alice ", "обычный текст"])
  func ignoresUnrelatedText(_ text: String) {
    let caret = NSRange(location: text.utf16.count, length: 0)
    #expect(MentionQuery(text: NSAttributedString(string: text), selection: caret) == nil)
  }

  @Test func recipientsFollowTextOrderAndIgnoreRepeatedUsersAndCode() {
    let first = CommunityPost.Owner(id: 1, accessHash: "a", nickname: "Ann")
    let second = CommunityPost.Owner(id: 2, accessHash: "b", nickname: "Alex")
    let model = CommunityEditorViewModel(rich: .init(
      markdown: "![](friendly://entity?id=2) ![](friendly://entity?id=1) "
        + "![](friendly://entity?id=3)",
      entities: ["1": .mention(first), "2": .mention(second), "3": .mention(second)]
    ))
    #expect(model.mentionedUsers == [second, first])
    model.loadSource("~~~\n![](friendly://entity?id=2)\n~~~\n\n![](friendly://entity?id=1)")
    #expect(model.mentionedUsers == [first])
    model.loadSource("No recipients")
    #expect(model.mentionedUsers.isEmpty)
  }

  @Test func pastingASingleMentionKeepsItInline() throws {
    let editor = makeEditor("Hi !")
    editor.model.setSelection(NSRange(location: 3, length: 0))
    let range = try #require(editor.view.selectedTextRange)
    let mention = EditorMention(id: "0", name: "Лена")
    let pasted = editor.view.photoClipboard.textPasteConfigurationSupporting(
      editor.view, combineItemAttributedStrings: [mention.text], for: range)
    #expect(pasted.length == 1)
    #expect(pasted.editorPlainText == "@Лена")
  }

  @Test func selectionReplacesOnlyActiveWordAndKeepsPunctuation() throws {
    let editor = makeEditor("👋 @алена, привет")
    editor.model.setSelection(NSRange(location: "👋 @ал".utf16.count, length: 0))
    let friend = CommunityPost.Owner(id: 42, accessHash: "test", nickname: "Алёна")
    #expect(editor.model.mentionQuery?.value == "ал")
    editor.model.selectMention(friend)
    #expect(editor.model.plainText == "👋 @Алёна, привет")
    #expect(editor.model.selection.location == "👋 ".utf16.count + 1)
    #expect(editor.model.mentionQuery == nil)
    #expect(editor.model.richText.entities == ["0": .mention(friend)])
    #expect(editor.model.markdown == "👋 ![](friendly://entity?id=0), привет")
    editor.model.undo()
    #expect(editor.model.richText.entities.isEmpty)
    editor.model.redo()
    #expect(editor.model.richText.entities == ["0": .mention(friend)])
  }

  @Test func typingAfterMentionPreservesIdentityAndRestoresName() throws {
    let editor = makeEditor("@")
    editor.model.restoreCursor(nil)
    let friend = CommunityPost.Owner(id: 7, accessHash: "test", nickname: "Лена")
    editor.model.selectMention(friend)
    editor.view.insertText(", привет")
    editor.model.refresh()
    let stored = editor.model.richText
    #expect(stored.markdown == "![](friendly://entity?id=0), привет")
    let reopened = makeEditor("")
    reopened.model.loadRichText(stored)
    #expect(reopened.model.plainText == "@Лена, привет")
    #expect(!reopened.model.sourceOnly)
    #expect(reopened.model.isMentionReply)
    #expect(reopened.model.richText == stored)
  }

  @Test func adjacentMentionsKeepIdentityAndDeleteAtomically() {
    let editor = makeEditor("")
    let friend = CommunityPost.Owner(id: 7, accessHash: "test", nickname: "Анна")
    let marker = "![](friendly://entity?id=0)"
    editor.model.loadRichText(.init(markdown: marker + marker, entities: ["0": .mention(friend)]))
    editor.model.restoreCursor(nil)
    #expect(editor.model.text.length == 2)
    #expect(editor.model.plainText == "@Анна@Анна")
    editor.view.deleteBackward()
    editor.model.refresh()
    #expect(editor.model.richText.markdown == marker)
    #expect(editor.model.richText.entities == ["0": .mention(friend)])
  }

  @Test func scrollingLeavesRoomBelowTheLastLine() throws {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = try #require(scenes.first)
    let window = try #require(scene.keyWindow)
    let editor = makeEditor(String(repeating: "Previous line\n\n", count: 45) + "@")
    editor.view.frame = CGRect(x: 0, y: 0, width: 300, height: 350)
    window.addSubview(editor.view)
    defer {
      editor.model.detach()
      editor.view.removeFromSuperview()
    }
    editor.model.restoreCursor(nil)
    editor.view.becomeFirstResponder()
    editor.view.layoutIfNeeded()
    let selection = try #require(editor.view.selectedTextRange)
    editor.view.reserveSpaceBelowCaret(forSuggestions: 184)
    let bottomOfLine = editor.view.caretRect(for: selection.end).maxY
    #expect(editor.view.bounds.maxY - bottomOfLine >= 183)
    editor.view.reserveSpaceBelowCaret(forSuggestions: 0)
    #expect(editor.view.contentInset.bottom == 0)
  }

  @Test func filtersAllFriendsInOriginalOrder() async throws {
    let users = ["Борис", "АЛИНА", "Галина"].enumerated().map {
      CommunityPost.Owner(id: Int64($0.offset), accessHash: "test", nickname: $0.element)
    }
    let model = withDependencies {
      $0[CommunityProfileService.self].mentionCandidates = { _ in users }
    } operation: { MentionSuggestionsModel() }
    model.start(.init(accountID: 1, token: "test", sessionID: "session"))
    await model.load()
    guard case let .results(all) = model.matches(""),
          case let .results(matches) = model.matches("лин"),
          case let .results(empty) = model.matches("x") else {
      Issue.record("Expected loaded friends")
      return
    }
    #expect(all == users)
    #expect(matches.map(\.nickname) == ["АЛИНА", "Галина"])
    #expect(empty.isEmpty)
  }
}
