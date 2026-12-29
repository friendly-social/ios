@testable import CommunityDraftServiceLive
@testable import CommunityEditorFeature
@testable import CommunityFeature
import CommunityService
import Foundation
import Testing

@MainActor struct CommunityMentionPublicationTests {
  @Test func privatePostRequiresAnAddresseeAfterDeletion() async {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let drafts = CommunityDraftServiceLive(directory: directory).postDrafts(7, "test", { true })
    let model = makeComposerModel(service: CommunityService(), drafts: drafts)
    defer { model.stop() }
    await model.restore()
    model.editor.loadSource("@")
    model.editor.restoreCursor(nil)
    model.editor.selectMention(.init(id: 8, accessHash: "test", nickname: "Аня"))
    model.setPrivate(true)
    #expect(model.canPublish)
    model.editor.loadSource("hello")
    #expect(model.needsPrivateRecipient)
    #expect(!model.canPublish)
    model.setPrivate(false)
    #expect(model.canPublish)
  }

  @Test(arguments: [false, true])
  func wirePayloadUsesUserIDAndKeepsReplyTarget(reply: Bool) async throws {
    let parent = reply ? PostDescriptor(id: 5, accessHash: "parent") : nil
    let friend = CommunityPost.Owner(id: 77, accessHash: "friend", nickname: "Аня")
    let rich = CommunityRichText(
      markdown: "![](friendly://entity?id=2)",
      entities: ["2": .mention(friend)]
    )
    let client = makeCommunityApi { request in
      let data = try #require(request.httpBody)
      let body = try JSONDecoder().decode(Body.self, from: data)
      #expect(body.rich.markdown == rich.markdown)
      #expect(body.rich.entities["2"]?.userId == friend.id)
      #expect(body.rich.entities["2"]?.type == "mention")
      #expect(body.replyTo?.post == parent)
      #expect(body.isPrivate == (reply ? nil : true))
      let response = try makeHTTPResponse(for: request, statusCode: 200)
      return (try JSONEncoder().encode(PostDescriptor(id: 9, accessHash: "test")), response)
    }
    _ = try await client.publish(
      rich,
      isPrivate: !reply,
      replyTo: parent.map { .init(post: $0, continueThread: false) },
      credentials: .init(accountID: 1, token: "test")
    )
  }

  @Test(arguments: [false, true])
  func restoredDraftPublishesTheSelectedUser(reply: Bool) async throws {
    let parent = PostDescriptor(id: 10, accessHash: "parent")
    let friend = CommunityPost.Owner(id: 8, accessHash: "test", nickname: "Аня")
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storage = CommunityDraftServiceLive(directory: directory)
    let drafts = reply
      ? storage.replyDrafts(parent, 7, "test", { true })
      : storage.postDrafts(7, "test", { true })
    let rich = CommunityRichText(
      markdown: "![](friendly://entity?id=0)",
      entities: ["0": .mention(friend)]
    )
    let service = publishingService(expected: rich, parent: reply ? parent : nil)
    let first = makeComposerModel(service: service, drafts: drafts, replyTo: reply ? parent : nil)
    await first.restore()
    first.editor.loadSource("@")
    first.editor.restoreCursor(nil)
    first.editor.selectMention(friend)
    if !reply { first.setPrivate(true) }
    #expect(await first.flushDraft())
    first.stop()
    let second = makeComposerModel(service: service, drafts: drafts, replyTo: reply ? parent : nil)
    await second.restore()
    #expect(second.editor.plainText == "@Аня")
    #expect(second.isPrivate == !reply)
    await second.publish()
    #expect(second.published?.id == 42)
    second.stop()
  }
}

private extension CommunityMentionPublicationTests {
  struct Body: Decodable {
    enum CodingKeys: String, CodingKey {
      case rich, replyTo
      case isPrivate = "private"
    }

    let isPrivate: Bool?
    let rich: Rich
    let replyTo: Reply?

    struct Rich: Decodable {
      let markdown: String
      let entities: [String: Mention]
    }

    struct Mention: Decodable {
      let type: String
      let userId: Int64
    }

    struct Reply: Decodable {
      let post: PostDescriptor
    }
  }

  private func publishingService(
    expected: CommunityRichText,
    parent: PostDescriptor?
  ) -> CommunityService {
    var service = CommunityService()
    service.publish = { post in
      #expect(parent == nil)
      #expect(post.rich == expected)
      #expect(post.isPrivate)
      return .init(id: 42, accessHash: "test")
    }
    service.reply = { target, rich in
      #expect(target.post == parent)
      #expect(rich == expected)
      return .init(id: 42, accessHash: "test")
    }
    return service
  }
}
