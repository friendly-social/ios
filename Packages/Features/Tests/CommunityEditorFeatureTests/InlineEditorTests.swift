@testable import CommunityEditorFeature
import Dependencies
import Foundation
import Models
import PhotosUI
import SwiftUI
import Testing
import UIKit

@MainActor
struct InlineEditorTests {
  @Test func bioCounterUsesTheServerLimitAndKeepsOverlongInput() {
    let model = CommunityEditorViewModel(
      source: "",
      characterLimit: UserDescription.maxLength,
      allowsPhotos: false
    )
    #expect(model.showsCharacterCount)
    let allowed = String(repeating: "🙂", count: UserDescription.maxLength / 2)
    model.loadSource(allowed)
    #expect(model.canPublish)
    model.loadSource(allowed + "🙂")
    #expect(model.isOverCharacterLimit)
    #expect(!model.canPublish)
    #expect(model.markdown == allowed + "🙂")
  }

  @Test func expandingKeepsTheInlineTextAndItsGeometryInPlace() throws {
    let model = CommunityEditorViewModel(source: "good morning!")
    let host = UIHostingController(rootView: inlineView(model, isExpanded: false))
    let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(x: 0, y: 0, width: 320, height: 240)
    window.rootViewController = host
    window.isHidden = false
    defer { window.isHidden = true }
    host.view.layoutIfNeeded()
    let before = try #require(textArea(in: host.view))
    let frame = before.frame
    let offset = before.contentOffset
    host.rootView = inlineView(model, isExpanded: true)
    host.view.setNeedsLayout()
    host.view.layoutIfNeeded()
    let after = try #require(textArea(in: host.view))
    #expect(after === before)
    #expect(after.frame == frame)
    #expect(after.contentOffset == offset)
  }

  @Test func photoFreeEditorNeverLoadsOrImportsPickerImages() async {
    let model = withDependencies {
      $0[EditorPhotoService.self].selectionData = { _ in
        Issue.record("A photo-free editor must not read a picker image")
        return Data()
      }
      $0[EditorPhotoService.self].restore = { _, _, _ in
        Issue.record("A photo-free editor must not prepare a photo")
        throw EditorPhotoError.unavailable
      }
    } operation: {
      CommunityEditorViewModel(source: "", characterLimit: 100, allowsPhotos: false)
    }
    model.start(session: .init(accountID: 7, token: "test-token", sessionID: "test-session"))
    #expect(!model.canInsertPhoto)
    await model.importPhotos([PhotosPickerItem(itemIdentifier: "generated-fixture")])
    await model.importMedia(.file(URL(filePath: "/unavailable.mp4")))
    #expect(model.mediaError == nil)
    #expect(model.photoError == nil)
    #expect(model.photoIDs().isEmpty)
  }

  @Test(arguments: [false, true])
  func photoFreePastePreservesTextAndRemovesAttachments(sharedAttributes: Bool) throws {
    let model = CommunityEditorViewModel(source: "", characterLimit: 100, allowsPhotos: false)
    let view = PhotoTextArea(usingTextLayoutManager: true)
    model.attach(view)
    let content = NSMutableAttributedString(string: "before ")
    content.append(NSAttributedString(attachment: NSTextAttachment()))
    content.append(NSAttributedString(string: "after"))
    if sharedAttributes {
      content.addAttribute(
        .attachment,
        value: NSTextAttachment(),
        range: NSRange(location: 0, length: content.length)
      )
    }
    let range = try #require(
      view.textRange(from: view.beginningOfDocument, to: view.beginningOfDocument)
    )
    let pasted = view.photoClipboard.textPasteConfigurationSupporting(
      view,
      combineItemAttributedStrings: [content],
      for: range
    )
    #expect(pasted.string == "before after")
    #expect(!pasted.containsEditorAttachment)
    #expect(model.photoIDs().isEmpty)
    model.detach()
  }
}

private extension InlineEditorTests {
  private func inlineView(
    _ model: CommunityEditorViewModel,
    isExpanded: Bool
  ) -> CommunityInlineEditorView {
    CommunityInlineEditorView(model: model, placeholder: .editorModeTitle, isExpanded: isExpanded)
  }

  private func textArea(in view: UIView) -> PhotoTextArea? {
    if let editor = view as? PhotoTextArea { return editor }
    return view.subviews.lazy.compactMap { textArea(in: $0) }.first
  }
}
