import CommunityApi
@testable import CommunityApiLive
import CommunityDraftService
@testable import CommunityDraftServiceLive
@testable import CommunityFeature
import CommunityService
@testable import CommunityServiceLive
import Dependencies
import Foundation
import Testing

@Suite(.serialized) @MainActor
struct CommunityPublicationTests {
  private let descriptor = PostDescriptor(id: 42, accessHash: "hash")

  @Test func restoringDraftDoesNotShowSavedNotice() async {
    let draft = MemoryDraft("Existing draft")
    let model = makeComposerModel(service: service { _ in descriptor }, drafts: draft.client)
    await model.restore()
    model.textChanged()
    #expect(model.draftSaved)
    #expect(!model.showsSavedNotice)
    model.stop()
  }

  @Test func autosaveNoticeAppearsThenExpiresAndCanAppearAgain() async {
    await withMainSerialExecutor {
      let clock = TestClock()
      let draft = MemoryDraft(nil)
      let model = makeComposerModel(service: service { _ in descriptor }, drafts: draft.client, clock: clock)
      await model.restore()
      defer { model.stop() }
      model.editor.loadSource("First draft")
      model.textChanged()
      #expect(!model.showsSavedNotice)
      await clock.advance(by: .milliseconds(500))
      #expect(!model.showsSavedNotice)
      await clock.advance(by: .milliseconds(500))
      #expect(model.showsSavedNotice)
      #expect(draft.text == "First draft")
      await clock.advance(by: .seconds(2))
      #expect(!model.showsSavedNotice)
      model.editor.loadSource("Second draft")
      model.textChanged()
      #expect(!model.showsSavedNotice)
      await clock.advance(by: .seconds(1))
      #expect(model.showsSavedNotice)
      #expect(draft.text == "Second draft")
    }
  }

  @Test func restoresAndPublishesExactMarkdown() async {
    let draft = MemoryDraft("  **Привет**\n\n| A | B |\n| - | - |\n| 1 | 2 |  ")
    let state = PublicationTestState()
    let model = makeComposerModel(service: service { text in
      await state.record(text)
      return descriptor
    }, drafts: draft.client)
    await model.restore()
    let source = model.editor.markdown
    await model.publish()
    #expect(state.submitted == [source])
    #expect(model.published == descriptor)
    #expect(draft.text == nil)
    #expect(!model.canPublish)
  }

  @Test func ambiguousFailureKeepsDraftAndDoesNotRetry() async {
    let draft = MemoryDraft("Текст")
    let state = PublicationTestState()
    let model = makeComposerModel(service: service { _ in
      await state.incrementCalls()
      throw CommunityError.outcomeUnknown
    }, drafts: draft.client)
    await model.restore()
    await model.publish()
    #expect(state.calls == 1)
    #expect(draft.text == "Текст")
    #expect(model.requiresRetryConfirmation)
    #expect(model.published == nil)
    #expect(model.canPublish)
  }

  @Test func duplicateTapAndLateSessionResponseAreIgnored() async {
    let draft = MemoryDraft("Текст")
    let state = PublicationTestState()
    let model = makeComposerModel(service: service { _ in
      await state.incrementCalls()
      return await state.waitForCompletion()
    }, drafts: draft.client, isCurrentSession: { state.current })
    await model.restore()
    let task = Task { await model.publish() }
    await withCheckedContinuation { state.started = $0 }
    await model.publish()
    #expect(state.calls == 1)
    state.current = false
    state.completion?.resume(returning: descriptor)
    await task.value
    #expect(model.published == nil)
    #expect(draft.text == "Текст")
  }

  @Test func cleanupFailureDoesNotTurnSuccessIntoFailure() async {
    let draft = MemoryDraft("Текст")
    draft.failRemove = true
    let model = makeComposerModel(service: service { _ in descriptor }, drafts: draft.client)
    await model.restore()
    await model.publish()
    #expect(model.published == descriptor)
    #expect(model.publicationError == nil)
    #expect(model.draftError != nil)
    #expect(!model.canPublish)
  }

  @Test func emptyAndOversizeCannotPublish() async {
    let state = PublicationTestState()
    let model = makeComposerModel(service: service { _ in
      await state.incrementCalls()
      return descriptor
    }, drafts: MemoryDraft(nil).client)
    await model.restore()
    model.editor.loadSource(" \n ")
    await model.publish()
    model.editor.loadSource(String(repeating: "😀", count: 5121))
    await model.publish()
    #expect(state.calls == 0)
  }

  @Test func flushSavesLatestTextBeforeClose() async {
    let draft = MemoryDraft(nil)
    let model = makeComposerModel(service: service { _ in descriptor }, drafts: draft.client)
    await model.restore()
    model.editor.loadSource("Первый")
    model.textChanged()
    model.editor.loadSource("Последний")
    model.textChanged()
    #expect(await model.flushDraft())
    #expect(draft.text == "Последний")
    #expect(model.draftSaved)
  }

  @Test func publishedPostSurvivesRefreshFailureAndIsNotRestoredAsDraft() async throws {
    let draft = MemoryDraft("Опубликовано")
    var service = self.service { _ in descriptor }
    service.list = { _ in throw CommunityError.unavailable }
    let feed = makeFeedModel(feedPreparation: .fixture, service: service, drafts: draft.client)
    await feed.didPublish(
      descriptor,
      submission: .init(rich: .init(markdown: "Опубликовано")),
      warning: "Не удалось удалить черновик"
    )
    feed.stop()
    await feed.load()
    #expect(feed.posts.map(\.id) == [42])
    #expect(feed.error != nil)
    feed.compose()
    let composer = try #require(feed.destination?.composer)
    await composer.restore()
    #expect(composer.editor.markdown.isEmpty)
  }

  @Test func draftFailuresDoNotBlockPublication() async {
    let drafts = CommunityDrafts(
      load: { throw CocoaError(.fileReadUnknown) },
      save: { _ in throw CocoaError(.fileWriteUnknown) },
      remove: {}
    )
    let model = makeComposerModel(service: service { _ in descriptor }, drafts: drafts)
    await model.restore()
    #expect(model.isReady)
    #expect(model.draftError != nil)
    model.editor.loadSource("Новый текст")
    #expect(await model.flushDraft() == false)
    await model.publish()
    #expect(model.published == descriptor)
  }

}

private extension CommunityPublicationTests {
  private func service(_ publish: @escaping @Sendable (String) async throws -> PostDescriptor) -> CommunityService {
    var service = CommunityService()
    service.publish = { try await publish($0.rich.markdown) }
    service.list = { _ in CommunityPage(data: [], nextId: nil) }
    return service
  }
}

@MainActor
private final class PublicationTestState {
  var submitted: [String] = []
  var calls = 0
  var completion: CheckedContinuation<PostDescriptor, Never>?
  var started: CheckedContinuation<Void, Never>?
  var current = true

  func record(_ text: String) { submitted.append(text) }
  func incrementCalls() { calls += 1 }

  func waitForCompletion() async -> PostDescriptor {
    await withCheckedContinuation { continuation in
      completion = continuation
      started?.resume()
    }
  }
}

@MainActor
private final class MemoryDraft {
  var text: String?
  var failRemove = false
  init(_ text: String?) { self.text = text }
  var client: CommunityDrafts {
    CommunityDrafts(load: { self.text.map { .init(content: $0) } }, save: { self.text = $0.content }, remove: {
      if self.failRemove { throw CocoaError(.fileWriteUnknown) }
      self.text = nil
    })
  }
}

struct CommunityLiveTests {
  @Test func requestMatchesBackendContract() async throws {
    let client = makeCommunityApi { request in
      #expect(request.url?.path == "/community")
      #expect(request.httpMethod == "POST")
      #expect(request.value(forHTTPHeaderField: "X-Token") == "test-token")
      #expect(request.value(forHTTPHeaderField: "X-User-Id") == "7")
      let data = try #require(request.httpBody)
      let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
      let rich = try #require(body["rich"] as? [String: Any])
      #expect(rich["markdown"] as? String == "**Привет**")
      #expect((rich["entities"] as? [String: Any])?.isEmpty == true)
      return (try communityPostJSON(markdown: "**Привет**"), try makeHTTPResponse(for: request, statusCode: 200))
    }
    let result = try await client.publish(
      .init(markdown: "**Привет**"),
      credentials: .init(accountID: 7, token: "test-token")
    )
    #expect(result == PostDescriptor(id: 42, accessHash: "hash"))
  }

  @Test func listDecodesConcretePlainPostsWithoutType() async throws {
    let client = makeCommunityApi { request in
      #expect(request.url?.path == "/community/list")
      let post = communityPostPayload(id: 1, markdown: "Hi ![](friendly://entity?id=0)", mentions: true)
      let data = try JSONSerialization.data(withJSONObject: ["data": [post], "nextId": "1"])
      return (data, try makeHTTPResponse(for: request, statusCode: 200))
    }
    let page = try await client.list(cursor: nil, credentials: .init(accountID: 7, token: "test-token"))
    #expect(page.data.count == 1)
    guard case .published = page.data.first else { Issue.record("Expected a published post"); return }
    #expect(page.data.first?.rich?.entities["0"] == .mention(.init(id: 7, accessHash: "hash", nickname: "Alex")))
    #expect(page.nextId == "1")
  }

  @Test(arguments: [401, 400, 500]) func statusClassification(status: Int) async throws {
    let client = makeCommunityApi { request in
      (Data(), try makeHTTPResponse(for: request, statusCode: status))
    }
    let expected: CommunityError = status == 401 ? .unauthorized : status == 400 ? .rejected(400) : .outcomeUnknown
    await #expect(throws: expected) {
      try await client.publish(
        .init(markdown: "Текст"),
        credentials: .init(accountID: 7, token: "test-token")
      )
    }
  }

  @Test func draftPersistenceIsolationAndLogout() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = CommunityDraftStore(directory: directory)
    try await store.save(.init(content: "**Текст**"), accountID: 1, sessionID: "one")
    let reopened = CommunityDraftStore(directory: directory)
    #expect(try await reopened.load(accountID: 1, sessionID: "one")?.content == "**Текст**")
    #expect(try await store.load(accountID: 2, sessionID: "two") == nil)
    #expect(try await store.load(accountID: 1, sessionID: "new-session") == nil)
    try await store.revoke(accountID: 1, sessionID: "one")
    await #expect(throws: CancellationError.self) {
      try await store.save(.init(content: "Поздняя запись"), accountID: 1, sessionID: "one")
    }
    #expect(try await reopened.load(accountID: 1, sessionID: "one") == nil)
  }

  @Test func draftStreamDeliversInitialSaveAndRemoval() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = CommunityDraftStore(directory: directory)
    let stream = try await store.updates(accountID: 1, sessionID: "one")
    var iterator = stream.makeAsyncIterator()
    let initial = await iterator.next()
    #expect(initial == .some(nil))
    try await store.save(.init(content: "draft"), accountID: 1, sessionID: "one")
    #expect(await iterator.next() == .some("draft"))
    try await store.remove(accountID: 1, sessionID: "one")
    let removed = await iterator.next()
    #expect(removed == .some(nil))
  }
}

func communityPostJSON(markdown: String, edited: Bool = false, mentions: Bool = false) throws -> Data {
  try JSONSerialization.data(withJSONObject: communityPostPayload(markdown: markdown, edited: edited, mentions: mentions))
}

func communityPostPayload(
  id: Int64 = 42, accessHash: String = "hash", markdown: String, edited: Bool = false, mentions: Bool = false
) -> [String: Any] {
  let user: [String: Any] = [
    "id": 7, "accessHash": "hash", "nickname": "Alex", "avatar": NSNull(),
    "email": NSNull(), "description": "", "interests": [], "socialLink": NSNull(), "friendship": "none",
  ]
  let entities: [String: Any] = mentions ? ["0": ["type": "mention", "user": user]] : [:]
  return [
    "id": id, "accessHash": accessHash, "instant": "2026-09-23T12:30:00.123456Z",
    "edited": edited, "owner": user, "replyPreviews": [], "newUnreadId": NSNull(),
    "rich": ["markdown": markdown, "entities": entities],
  ]
}
