import CommunityApi
@testable import CommunityApiLive
import CommunityDraftService
@testable import CommunityFeature
import CommunityService
@testable import CommunityServiceLive
import Foundation
import Testing

struct CommunityFeedRedesignTests {
  @MainActor @Test(arguments: [true, false])
  func undoRepostRemovesOnlyTheOwnProfileRow(ownProfile: Bool) async throws {
    let viewer = CommunityPost.Owner(id: 7, accessHash: "viewer", nickname: "Me")
    let root = CommunityPost.published(.init(
      descriptor: .init(id: 1, accessHash: "hash"),
      rich: .init(markdown: "Post"),
      owner: .init(id: 3, accessHash: "owner", nickname: "Author"),
      date: .now,
      edited: false,
      sharedBy: [viewer]
    ))
    var service = makeService(list: { _ in .init(data: [root], nextId: nil) })
    service.authorPosts = { _, _ in .init(data: [root], nextId: nil) }
    service.details = { _ in
      .init(post: root, upstream: [], replies: .init(data: [], nextId: nil))
    }
    service.markRead = { _ in }
    service.unshare = { _ in }
    service.share = { _ in }
    let feed = makeFeedModel(
      service: service,
      drafts: .init(load: { nil }, save: { _ in }, remove: {}),
      profileSelection: ownProfile ? .current : nil,
      initialCurrentUser: viewer
    )
    await feed.load()
    let detail = feed.makeDetails(for: try #require(feed.feedPosts.first))
    defer { detail.stop() }
    #expect(detail.start())
    await detail.load()
    await detail.toggleShare()
    #expect(feed.posts.isEmpty == ownProfile)
    await detail.toggleShare()
    #expect(feed.posts == [root])
  }

  @MainActor @Test func authorPagesUseTheirOwnCursorAndKeepEarlierRowsOnFailure() async {
    var service = CommunityService()
    service.authorPosts = { selection, cursor in
      #expect(selection == .current)
      guard cursor != "missing" else { throw CommunityError.rejected(404) }
      let id: Int64 = cursor == nil ? 1 : 2
      let item = CommunityPost.awaitingDetails(.init(
        descriptor: .init(id: id, accessHash: "author"), text: "Post \(id)"))
      return .init(data: [item], nextId: cursor == nil ? "second" : "missing")
    }
    let model = makeFeedModel(
      service: service, drafts: .init(load: { nil }, save: { _ in }, remove: {}),
      profileSelection: .current
    )
    await model.load()
    await model.load(more: true)
    #expect(model.hasMoreThanOnePage)
    await model.load(more: true)
    #expect(model.error != nil)
    #expect(model.posts.map(\.id) == [1, 2])
    #expect(model.nextID == "missing")
  }

  @Test func authorPageUsesProfileIdentityAndServerCursor() async throws {
    let client = makeCommunityApi { request in
      #expect(request.url?.path == "/community/from/17/user-hash/older")
      #expect(request.value(forHTTPHeaderField: "X-User-Id") == "7")
      let post = communityPostPayload(id: 3, markdown: "Private", edited: false)
        .merging(["private": true, "newUnreadId": 45]) { _, value in value }
      let data = try JSONSerialization.data(withJSONObject: ["data": [post], "nextId": "3"])
      return (data, try makeHTTPResponse(for: request, statusCode: 200))
    }
    let page = try await client.authorPosts(
      id: 17,
      accessHash: "user-hash",
      cursor: "older",
      credentials: .init(accountID: 7, token: "test")
    )
    #expect(page.nextId == "3")
    #expect(page.data.first?.isPrivate == true && page.data.first?.newUnreadID == 45)
  }

  @MainActor @Test func successfulDiscussionReadClearsOnlyItsFeedMarker() async throws {
    var unread = CommunityPost.published(.init(
      descriptor: .init(id: 1, accessHash: "post"),
      text: "Hello",
      owner: .init(id: 8, accessHash: "user", nickname: "Kai"),
      date: .now,
      edited: false,
      newUnreadID: 9
    ))
    let item = unread
    var service = makeService(list: { _ in .init(data: [item], nextId: nil) })
    service.details = { _ in
      .init(post: item, upstream: [], replies: .init(data: [], nextId: nil))
    }
    service.markRead = { _ in }
    let drafts = CommunityDrafts(load: { nil }, save: { _ in }, remove: {})
    let model = makeFeedModel(service: service, drafts: drafts)
    let otherList = makeFeedModel(service: service, drafts: drafts)
    await otherList.load()
    await model.load()
    let detail = model.makeDetails(for: try #require(model.feedPosts.first))
    #expect(detail.start())
    await detail.load()
    unread.newUnreadID = nil
    #expect(model.posts == [unread])
    #expect(otherList.posts == [unread])
    await otherList.load()
    #expect(otherList.posts == [item])
  }

  @MainActor @Test func feedUsesInjectedPreparation() async {
    let post = CommunityPost.awaitingDetails(.init(
      descriptor: .init(id: 1, accessHash: "post"), text: "Injected"))
    let preparation = CommunityFeedPreparationService(
      prepareDocument: { source in
        #expect(source == "Injected")
        return nil
      },
      prepareRichDocument: { _, _ in nil }
    )
    let model = makeFeedModel(
      feedPreparation: preparation,
      service: makeService(list: { _ in
        .init(data: [post], nextId: nil)
      }), drafts: .init(load: { nil }, save: { _ in }, remove: {}))
    await model.load()
    #expect(model.feedPosts.first?.content.source == "Injected")
    #expect(model.feedPosts.first?.content.excerpt == nil)
  }

  @Test func preparationReusesUnchangedContentAndRebuildsEditedPost() async throws {
    let service = CommunityFeedPreparationService.fixture
    let first = CommunityPost.awaitingDetails(.init(
      descriptor: .init(id: 1, accessHash: "first"), text: "**First**"))
    let second = CommunityPost.awaitingDetails(.init(
      descriptor: .init(id: 2, accessHash: "second"), text: "Second"))
    let original = try await service.prepare([first], reusing: [])
    let next = try await service.prepare([first, second], reusing: original)
    #expect(next.map(\.id) == [1, 2])
    #expect(next[0].content === original[0].content)
    #expect(next.allSatisfy { $0.content.excerpt != nil })
    let changed = CommunityPost.awaitingDetails(.init(descriptor: first.descriptor, text: "Changed", edited: true))
    let edited = try await service.prepare([changed, second], reusing: next)
    #expect(edited[0].content !== next[0].content)
    #expect(edited[0].content.source == "Changed")
    #expect(edited[1].content === next[1].content)
  }

  @Test func preparationDoesNotReuseUnparsedReply() async throws {
    let service = CommunityFeedPreparationService.fixture
    let reply = CommunityPost.awaitingDetails(.init(
      descriptor: .init(id: 3, accessHash: "reply"), text: "**Bold**"))
    let unparsed = CommunityFeedPost(
      post: reply, content: .init(source: reply.text, document: nil))

    let prepared = try await service.prepare([reply], reusing: [unparsed])

    #expect(prepared[0].content !== unparsed.content)
    #expect(prepared[0].content.excerpt != nil)
  }

  @MainActor @Test func loadedAndPublishedPostsAlreadyHavePreparedContent() async throws {
    let first = CommunityPost.awaitingDetails(.init(
      descriptor: .init(id: 1, accessHash: "first"), text: "**First**"))
    let second = CommunityPost.awaitingDetails(.init(
      descriptor: .init(id: 2, accessHash: "second"), text: "Second"))
    let model = makeFeedModel(feedPreparation: .fixture, service: makeService(
      list: { cursor in
        cursor == nil ? .init(data: [first], nextId: "next") : .init(data: [second], nextId: nil)
      }
    ), drafts: .init(load: { nil }, save: { _ in }, remove: {}))
    await model.load()
    let content = try #require(model.feedPosts.first?.content)
    #expect(content.excerpt != nil)
    await model.load(more: true)
    #expect(model.feedPosts.count == 2)
    #expect(model.feedPosts[0].content === content)
    #expect(model.feedPosts[1].content.excerpt != nil)
    await model.didPublish(
      .init(id: 3, accessHash: "third"),
      submission: .init(rich: .init(markdown: "Published")),
      warning: nil
    )
    model.stop()
    #expect(model.feedPosts.first?.content.source == "Published")
    #expect(model.feedPosts.first?.content.excerpt != nil)
  }

  @Test func cancelledPreparationDoesNotReturnAPartialPage() async {
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return try await CommunityFeedPreparationService.fixture.prepare([
        .awaitingDetails(.init(descriptor: .init(id: 1, accessHash: "first"), text: "Text"))
      ], reusing: [])
    }
    do {
      _ = try await task.value
      Issue.record("Cancelled preparation must not publish a partial page")
    } catch is CancellationError {
    } catch {
      Issue.record(error)
    }
  }

  @MainActor @Test func deletedPostsAreHiddenWithoutLosingPagination() async {
    let deleted = CommunityPost.deleted(.init(descriptor: .init(id: 1, accessHash: "hash"), date: .distantPast))
    let model = makeFeedModel(feedPreparation: .fixture, service: makeService(list: { _ in
      .init(data: [deleted], nextId: "next")
    }), drafts: .init(load: { nil }, save: { _ in }, remove: {}))
    await model.load()
    #expect(model.posts.isEmpty)
    #expect(model.nextID == "next")
  }

  @MainActor @Test func laterPageTombstoneRemovesPreviouslyLoadedPost() async {
    let descriptor = PostDescriptor(id: 1, accessHash: "hash")
    let visible = CommunityPost.published(.init(descriptor: descriptor, text: "Text", owner: .init(id: 7, accessHash: "owner", nickname: "Alex"), date: .distantPast, edited: false))
    let model = makeFeedModel(feedPreparation: .fixture, service: makeService(list: { cursor in
      cursor == nil
        ? .init(data: [visible], nextId: "next")
        : .init(data: [.deleted(.init(descriptor: descriptor, date: .distantPast))], nextId: nil)
    }), drafts: .init(load: { nil }, save: { _ in }, remove: {}))
    await model.load()
    #expect(model.posts.count == 1)
    await model.load(more: true)
    #expect(model.posts.isEmpty)
  }

  @Test(arguments: ["plain", "deleted"])
  func decodesReplyParticipants(type: String) throws {
    var payload = communityPostPayload(id: 1, accessHash: "post", markdown: "Post")
    payload["type"] = type
    payload["replyPreviews"] = [["id": 3, "accessHash": "participant", "nickname": "Reader",
      "avatar": ["id": 4, "accessHash": "avatar"]]]
    if type == "deleted" {
      for key in ["rich", "edited", "owner"] { payload.removeValue(forKey: key) }
    }
    let data = try JSONSerialization.data(withJSONObject: payload)
    let post = try JSONDecoder().decode(CommunityPostResponse.self, from: data).post
    #expect(post.replyPreviews == [.init(id: 3, accessHash: "participant", nickname: "Reader", avatar: .init(id: 4, accessHash: "avatar"))])
  }

  @Test func replyRequestIncludesParentAndExactMarkdown() async throws {
    let client = makeCommunityApi { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path == "/community")
      let bytes = try #require(request.httpBody)
      let body = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
      let rich = try #require(body["rich"] as? [String: Any])
      #expect(rich["markdown"] as? String == "**Reply**")
      #expect((rich["entities"] as? [String: Any])?.isEmpty == true)
      let reply = try #require(body["replyTo"] as? [String: Any])
      #expect(reply["continueThread"] as? Bool == false)
      let parent = try #require(reply["post"] as? [String: Any])
      #expect(parent["id"] as? Int == 1)
      #expect(parent["accessHash"] as? String == "parent")
      let post = communityPostPayload(id: 2, accessHash: "reply", markdown: "**Reply**")
      return (try JSONSerialization.data(withJSONObject: post), try makeHTTPResponse(for: request, statusCode: 200))
    }
    let result = try await client.publish(
      .init(markdown: "**Reply**"),
      replyTo: .init(post: .init(id: 1, accessHash: "parent"), continueThread: false),
      credentials: .init(accountID: 7, token: "test")
    )
    #expect(result == .init(id: 2, accessHash: "reply"))
  }

  @MainActor @Test func replyUsesIsolatedDraftAndDoesNotInsertRootPost() async throws {
    let parent = CommunityPost.published(.init(descriptor: .init(id: 1, accessHash: "parent"), text: "Post", owner: .init(id: 7, accessHash: "owner", nickname: "Alex"), date: .distantPast, edited: false))
    let submission = ReplySubmission()
    var rootDraft = "Root draft"
    var replyDraft: String? = "Reply draft"
    var service = makeService(list: { _ in .init(data: [parent], nextId: nil) })
    service.publish = { _ in Issue.record("Root publication must not be used"); throw CommunityError.unavailable }
    service.reply = { descriptor, text in
      await submission.record(descriptor: descriptor.post, text: text.markdown)
      return .init(id: 2, accessHash: "reply")
    }
    let model = makeFeedModel(feedPreparation: .fixture, service: service, drafts: .init(load: { .init(content: rootDraft) }, save: { rootDraft = $0.content }, remove: { rootDraft = "" }), replyDrafts: { descriptor in
      #expect(descriptor == parent.descriptor)
      return .init(load: { replyDraft.map { .init(content: $0) } }, save: { replyDraft = $0.content }, remove: { replyDraft = nil })
    })
    await model.load()
    let newPostTitle = model.composerTitle
    model.reply(to: parent)
    #expect(model.composerTitle != newPostTitle)
    try await publishRestoredReply(in: model)
    #expect(await submission.descriptor == parent.descriptor)
    #expect(await submission.text == "Reply draft")
    #expect(rootDraft == "Root draft")
    #expect(replyDraft == nil)
    #expect(model.posts == [parent])
    #expect(model.destination?.composer == nil)
    model.compose()
    #expect(model.composerTitle == newPostTitle)
    model.stop()
  }

  @MainActor @Test func expiredSessionCannotLoadProfileOrOpenComposer() async {
    let drafts = CommunityDrafts(load: { nil }, save: { _ in }, remove: {})
    let model = makeFeedModel(feedPreparation: .fixture, service: makeService(list: { _ in .init(data: [], nextId: nil) }), drafts: drafts, loadCurrentUser: {
      Issue.record("Expired session must not request a profile")
      return nil
    }, isCurrentSession: { false })
    await model.loadProfile()
    model.compose()
    model.reply(to: .awaitingDetails(.init(descriptor: .init(id: 1, accessHash: "hash"), text: "Post")))
    #expect(model.currentUser == nil)
    #expect(model.destination?.composer == nil)
  }

  @MainActor @Test func cachedProfileShowsBeforeRefreshAndUpdatesFromServer() async {
    let cached = CommunityPost.Owner(id: 7, accessHash: "owner", nickname: "Cached")
    let fresh = CommunityPost.Owner(id: 7, accessHash: "owner", nickname: "Fresh")
    let model = makeFeedModel(
      feedPreparation: .fixture,
      service: makeService(list: { _ in .init(data: [], nextId: nil) }),
      drafts: .init(load: { nil }, save: { _ in }, remove: {}),
      initialCurrentUser: cached,
      loadCurrentUser: { fresh })
    #expect(model.currentUser == cached)
    await model.loadProfile()
    #expect(model.currentUser == fresh)
  }
}

private actor ReplySubmission {
  private(set) var descriptor: PostDescriptor?
  private(set) var text: String?

  func record(descriptor: PostDescriptor, text: String) {
    self.descriptor = descriptor
    self.text = text
  }
}

private extension CommunityFeedRedesignTests {
  private func makeService(
    list: @escaping @Sendable (String?) async throws -> CommunityPage
  ) -> CommunityService {
    var service = CommunityService()
    service.publish = { _ in throw CommunityError.unavailable }
    service.list = list
    return service
  }

  @MainActor
  private func publishRestoredReply(in model: CommunityViewModel) async throws {
    let composer = try #require(model.destination?.composer)
    await composer.restore()
    #expect(composer.editor.markdown == "Reply draft")
    await composer.publish()
    #expect(composer.published != nil)
  }
}
