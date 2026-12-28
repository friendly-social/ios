@testable import CommunityFeature
import CommunityService
import Foundation
import Testing

@MainActor
struct CommunityRichEditTests {
  @Test func editPreservesReferencedMentionAndSavedPost() async throws {
    let owner = CommunityPost.Owner(id: 12, accessHash: "user", nickname: "Alice")
    let rich = CommunityRichText(
      markdown: "Hello ![](friendly://entity?id=0)", entities: ["0": .mention(owner)])
    let state = RichEditState()
    var service = CommunityService()
    service.edit = { _, value in
      await state.record(value)
      return Self.post(value, edited: true)
    }
    var saved: CommunityPost?
    let model = makeEditModel(post: Self.post(rich), service: service, onSaved: { saved = $0 })
    #expect(!model.editor.sourceOnly)
    #expect(model.editor.plainText == "Hello @Alice")
    model.editor.loadSource("Hello again ![](friendly://entity?id=0)")
    await model.saveButtonTapped()
    let expected = CommunityRichText(markdown: model.editor.markdown, entities: rich.entities)
    #expect(state.rich == expected)
    #expect(saved?.rich == expected)
  }

  @Test func deletingMentionRemovesOnlyItsEntity() async throws {
    let owner = CommunityPost.Owner(id: 12, accessHash: "user", nickname: "Alice")
    let rich = CommunityRichText(
      markdown: "![](friendly://entity?id=0) <friendly-entity id=\"1\"></friendly-entity>",
      entities: ["0": .mention(owner), "1": .mention(owner)])
    let state = RichEditState()
    var service = CommunityService()
    service.edit = { _, value in
      await state.record(value)
      return Self.post(value, edited: true)
    }
    let model = makeEditModel(post: Self.post(rich), service: service)
    model.editor.loadSource("Hello <friendly-entity id=\"1\"></friendly-entity>")
    await model.saveButtonTapped()
    #expect(state.rich?.entities == ["1": .mention(owner)])
  }

  @Test func editPreservesMentionInHtmlBlock() async {
    let owner = CommunityPost.Owner(id: 12, accessHash: "user", nickname: "Alice")
    let reference = #"<friendly-entity   id="2"  ></friendly-entity>"#
    let rich = CommunityRichText(markdown: "\(reference)\n\nHello", entities: ["2": .mention(owner)])
    let state = RichEditState()
    var service = CommunityService()
    service.edit = { _, value in
      await state.record(value)
      return Self.post(value, edited: true)
    }
    let model = makeEditModel(post: Self.post(rich), service: service)
    model.editor.loadSource("\(reference)\n\nHello again")
    await model.saveButtonTapped()
    #expect(state.rich?.entities == rich.entities)
  }
}

private extension CommunityRichEditTests {
  nonisolated static func post(_ rich: CommunityRichText, edited: Bool = false) -> CommunityPost {
    .published(.init(
      descriptor: .init(id: 42, accessHash: "post"), rich: rich,
      owner: .init(id: 7, accessHash: "owner", nickname: "Author"),
      date: .init(timeIntervalSince1970: 0), edited: edited))
  }
}

@MainActor
private final class RichEditState {
  var rich: CommunityRichText?

  func record(_ rich: CommunityRichText) { self.rich = rich }
}
