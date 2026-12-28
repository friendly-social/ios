import CommunityApi
@testable import CommunityApiLive
import CommunityDraftService
@testable import CommunityFeature
import CommunityService
import CommunityServiceLive
import CustomDump
import Foundation
import Testing

@MainActor
struct CommunityMutationTests {
  @Test func discussionCanOpenReplyWhilePostEditorIsPresented() throws {
    let original = try post()
    let model = makeDetailModel(post: original, service: service())
    model.edit(original)
    #expect(model.destination?.editor != nil)
    model.reply(to: original)
    #expect(model.destination?.composer === model.replyComposer)
  }

  @Test func discussionReadUsesDescriptorAndSessionHeaders() async throws {
    let api = makeCommunityApi { request in
      expectNoDifference(request.httpMethod, "POST")
      expectNoDifference(request.url?.path, "/community/42/post-hash/read")
      expectNoDifference(request.value(forHTTPHeaderField: "X-User-Id"), "7")
      expectNoDifference(request.value(forHTTPHeaderField: "X-Token"), "token")
      #expect(request.httpBody == nil)
      return (Data(), try makeHTTPResponse(for: request, statusCode: 200))
    }
    try await api.markRead(.init(id: 42, accessHash: "post-hash"),
                           credentials: .init(accountID: 7, token: "token"))
  }

  @Test func postActionVisibilityDoesNotValidateSession() throws {
    var checks = 0
    let model = makeFeedModel(
      service: service(),
      drafts: drafts, isCurrentSession: { checks += 1; return true })
    #expect(model.showsPostActions(for: try post()))
    #expect(!model.showsPostActions(for: try post(ownerID: 8)))
    #expect(checks == 0)
  }

  @Test func staleSessionRejectsPostActions() async throws {
    let original = try post()
    let state = MutationTestState()
    let model = makeFeedModel(
      service: service(delete: { _ in await state.incrementCalls() }),
      drafts: drafts, isCurrentSession: { state.current })
    state.current = false
    #expect(!model.canManage(original))
    model.editButtonTapped(original)
    await model.deleteConfirmed(original)
    #expect(model.destination?.editor == nil)
    #expect(state.calls == 0)
  }

  @Test func editPreservesMetadataAndExactMarkdown() async throws {
    let original = try post()
    let source = "  # План\n\n| A | B |\n|---|---|\n| 1 | 2 |\n"
    var saved: CommunityPost?
    let state = MutationTestState()
    let model = makeEditModel(post: original, service: service(edit: { id, text in
      #expect(id == 42)
      #expect(text == source)
      await state.incrementCalls()
    }), onSaved: { saved = $0 })
    #expect(model.editor.markdown == original.text)
    #expect(!model.canSave)
    model.editor.loadSource(source)
    await model.saveButtonTapped()
    await model.saveButtonTapped()
    #expect(state.calls == 1)
    #expect(model.isSaved)
    #expect(saved?.text == source)
    #expect(saved?.edited == true)
    #expect(saved?.owner?.id == original.owner?.id)
    #expect(saved?.date == original.date)
    #expect(saved?.accessHash == original.accessHash)
  }

  @Test func invalidAndUnchangedEditNeverSends() async throws {
    let state = MutationTestState()
    let model = makeEditModel(post: try post(), service: service(edit: { _, _ in await state.incrementCalls() }))
    await model.saveButtonTapped()
    model.editor.loadSource(" \n")
    await model.saveButtonTapped()
    model.editor.loadSource(String(repeating: "😀", count: 5121))
    await model.saveButtonTapped()
    #expect(state.calls == 0)
  }

  @Test(arguments: [CommunityError.rejected(400), .outcomeUnknown])
  func failedEditKeepsTextWithoutAutomaticRetry(error: CommunityError) async throws {
    let state = MutationTestState()
    let model = makeEditModel(post: try post(), service: service(edit: { _, _ in
      await state.incrementCalls()
      throw error
    }))
    let source = "Change ![](friendly://entity?id=0)"
    model.editor.loadSource(source)
    await model.saveButtonTapped()
    #expect(state.calls == 1)
    #expect(model.editor.markdown == source)
    #expect(model.requiresRetryConfirmation == (error == .outcomeUnknown))
    #expect(!model.isSaved)
    #expect(model.canSave)
    #expect(model.error != nil)
  }

  @Test func duplicateSaveAndLateSessionResponseAreIgnored() async throws {
    let state = MutationTestState()
    var saved = false
    let model = makeEditModel(post: try post(), service: service(edit: { _, _ in
      await state.incrementCalls()
      await state.waitForVoidCompletion()
    }), isCurrentSession: { state.current }, onSaved: { _ in saved = true })
    model.editor.loadSource("Новый текст")
    let task = Task { await model.saveButtonTapped() }
    await withCheckedContinuation { state.started = $0 }
    await model.saveButtonTapped()
    #expect(state.calls == 1)
    state.current = false
    state.voidCompletion?.resume()
    await task.value
    #expect(!saved)
    #expect(!model.isSaved)
  }

  @Test func onlyOwnPostsCanBeManaged() async throws {
    let state = MutationTestState()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(delete: { _ in await state.incrementCalls() }), drafts: drafts, accountID: 7)
    let other = try post(ownerID: 8)
    #expect(!model.canManage(other))
    model.editButtonTapped(other)
    await model.deleteConfirmed(other)
    #expect(model.destination?.editor == nil)
    #expect(state.calls == 0)
    #expect(model.canManage(try post()))
  }

  @Test func newlyPublishedPostCanBeEditedBeforeDetailsArrive() async throws {
    let state = MutationTestState()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(
      list: { _ in throw CommunityError.unavailable },
      edit: { _, text in await state.recordEditedText(text) }
    ), drafts: drafts, accountID: 7)
    await publishLocally(in: model)
    await model.load()
    let post = try #require(model.posts.first)
    guard case .awaitingDetails = post else { Issue.record("Expected local confirmed post"); return }
    #expect(model.canManage(post))
    model.editButtonTapped(post)
    let editor = try #require(model.destination?.editor)
    editor.editor.loadSource("Изменён")
    await editor.saveButtonTapped()
    #expect(state.editedText == "Изменён")
    #expect(model.notice == nil)
    #expect(model.posts.first?.text == "Изменён")
    #expect(model.posts.first?.date != nil)
    #expect(model.posts.first?.owner?.id == 7)
  }

  @Test func newlyPublishedPostCanBeDeletedBeforeDetailsArrive() async throws {
    let state = MutationTestState()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(delete: { id in await state.recordDeletedID(id) }), drafts: drafts, accountID: 7)
    await publishLocally(in: model)
    let post = try #require(model.posts.first)
    await model.deleteConfirmed(post)
    #expect(state.deletedID == 42)
    #expect(model.posts.isEmpty)
    await model.load()
    #expect(model.posts.isEmpty)
  }

  @Test func hydrationDuringEditPreservesServerMetadata() async throws {
    let fullPost = try post()
    let state = MutationTestState()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(
      list: { _ in .init(data: [fullPost], nextId: nil) },
      edit: { _, _ in await state.waitForVoidCompletion() }
    ), drafts: drafts, accountID: 7)
    await publishLocally(in: model, descriptor: fullPost.descriptor)
    let local = try #require(model.posts.first)
    model.editButtonTapped(local)
    let editor = try #require(model.destination?.editor)
    editor.editor.loadSource("Правка")
    let save = Task { await editor.saveButtonTapped() }
    await withCheckedContinuation { state.started = $0 }
    await model.load()
    #expect(model.posts.count == 1)
    state.voidCompletion?.resume()
    await save.value
    let updated = try #require(model.posts.first)
    #expect(updated.text == "Правка")
    #expect(updated.edited)
    #expect(updated.descriptor == fullPost.descriptor)
    #expect(updated.owner == fullPost.owner)
    #expect(updated.date == fullPost.date)
  }

  @Test func deletedPostsCannotBeManagedOrEdited() async throws {
    let deleted = CommunityPost.deleted(.init(descriptor: .init(id: 42, accessHash: "hash"), date: .init(timeIntervalSince1970: 0)))
    let model = makeFeedModel(feedPreparation: .fixture, service: service(), drafts: drafts, accountID: 7)
    #expect(!model.canManage(deleted))
    model.editButtonTapped(deleted)
    #expect(model.destination?.editor == nil)
    let editor = makeEditModel(post: deleted, service: service())
    editor.editor.loadSource("Нельзя восстановить редактированием")
    #expect(!editor.canSave)
  }

  @Test func successfulEditUpdatesFeedWithoutTouchingDraft() async throws {
    let original = try post()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(list: { _ in .init(data: [original], nextId: nil) }), drafts: drafts, accountID: 7)
    await model.load()
    model.editButtonTapped(original)
    let editor = try #require(model.destination?.editor)
    editor.editor.loadSource("Изменён")
    await editor.saveButtonTapped()
    #expect(model.posts.first?.text == "Изменён")
    #expect(model.posts.first?.edited == true)
    #expect(model.feedPosts.first?.content.source == "Изменён")
    #expect(model.feedPosts.first?.content.excerpt != nil)
  }

  @Test func reopeningFeedEditorUsesSavedEntities() async throws {
    let owner = CommunityPost.Owner(id: 7, accessHash: "owner-hash", nickname: "Автор")
    let descriptor = PostDescriptor(id: 42, accessHash: "post-hash")
    let reference = "![](friendly://entity?id=0)"
    let original = CommunityPost.published(.init(
      descriptor: descriptor, rich: .init(markdown: "Hello \(reference)", entities: ["0": .mention(owner)]),
      owner: owner, date: .distantPast, edited: false
    ))
    let updated = CommunityPost.published(.init(
      descriptor: descriptor, text: "Saved", owner: owner, date: .distantPast, edited: true
    ))
    var client = service(list: { _ in .init(data: [original], nextId: nil) })
    client.edit = { _, rich in
      #expect(rich.entities.isEmpty)
      return updated
    }
    let model = makeFeedModel(feedPreparation: .fixture, service: client, drafts: drafts, accountID: 7)
    await model.load()
    model.editButtonTapped(original)
    let editor = try #require(model.destination?.editor)
    editor.editor.loadSource("Hello")
    await editor.saveButtonTapped()
    model.sheetDestination = nil
    let saved = try #require(model.posts.first)
    #expect(saved == updated)
    model.editButtonTapped(saved)
    #expect(model.destination?.editor?.editor.markdown == "Saved")
  }

  @Test func deletionWaitsForSuccessAndRejectsDuplicateTap() async throws {
    let original = try post()
    let state = MutationTestState()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(list: { _ in .init(data: [original], nextId: nil) }, delete: { id in
      #expect(id == original.id)
      await state.incrementCalls()
      await state.waitForVoidCompletion()
    }), drafts: drafts, accountID: 7)
    await model.load()
    let task = Task { await model.deleteConfirmed(original) }
    await withCheckedContinuation { state.started = $0 }
    #expect(model.posts.count == 1)
    #expect(model.deletingID == original.id)
    await model.deleteConfirmed(original)
    #expect(state.calls == 1)
    state.voidCompletion?.resume()
    await task.value
    #expect(model.posts.isEmpty)
    #expect(model.deletingID == nil)
    #expect(model.mutationError == nil)
  }

  @Test func failedDeletionKeepsCardAndReportsUncertainResult() async throws {
    let original = try post()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(list: { _ in .init(data: [original], nextId: nil) }, delete: { _ in throw CommunityError.outcomeUnknown }), drafts: drafts, accountID: 7)
    await model.load()
    await model.deleteConfirmed(original)
    #expect(model.posts.count == 1)
    #expect(model.mutationError != nil)
    #expect(model.deletingID == nil)
  }

  @Test func oldRefreshCannotRestoreDeletedPost() async throws {
    let original = try post()
    let state = MutationTestState()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(list: { _ in
      await state.waitForPageCompletion()
    }), drafts: drafts, accountID: 7)
    let task = Task { await model.load() }
    await withCheckedContinuation { state.started = $0 }
    await model.deleteConfirmed(original)
    state.pageCompletion?.resume(returning: .init(data: [original], nextId: nil))
    await task.value
    #expect(model.posts.isEmpty)
    #expect(!model.isLoading)
  }

  @Test func mutationsExpireUnauthorizedSession() async throws {
    let original = try post()
    var expirations = 0
    let client = service(edit: { _, _ in throw CommunityError.unauthorized }, delete: { _ in throw CommunityError.unauthorized })
    let model = makeEditModel(post: original, service: client, onUnauthorized: { expirations += 1 })
    model.editor.loadSource("Изменения")
    await model.saveButtonTapped()
    let feed = makeFeedModel(feedPreparation: .fixture, service: client, drafts: drafts, accountID: 7, onUnauthorized: { expirations += 1 })
    await feed.deleteConfirmed(original)
    #expect(expirations == 2)
    #expect(!model.isSaved)
  }

  @Test func oldRefreshCannotOverwriteSavedEdit() async throws {
    let original = try post()
    let state = MutationTestState()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(list: { _ in
      if await state.nextRequest() == 1 { return .init(data: [original], nextId: nil) }
      return await state.waitForPageCompletion()
    }), drafts: drafts, accountID: 7)
    await model.load()
    let task = Task { await model.load() }
    await withCheckedContinuation { state.started = $0 }
    model.editButtonTapped(original)
    let editor = try #require(model.destination?.editor)
    editor.editor.loadSource("Новый текст")
    await editor.saveButtonTapped()
    state.pageCompletion?.resume(returning: .init(data: [original], nextId: nil))
    await task.value
    #expect(model.posts.first?.text == "Новый текст")
    #expect(model.posts.first?.edited == true)
  }

  @Test func lateDeletionDoesNotUpdateExpiredSession() async throws {
    let original = try post()
    let state = MutationTestState()
    let model = makeFeedModel(feedPreparation: .fixture, service: service(list: { _ in .init(data: [original], nextId: nil) }, delete: { _ in
      await state.waitForVoidCompletion()
    }), drafts: drafts, accountID: 7, isCurrentSession: { state.current })
    await model.load()
    let task = Task { await model.deleteConfirmed(original) }
    await withCheckedContinuation { state.started = $0 }
    state.current = false
    state.voidCompletion?.resume()
    await task.value
    #expect(model.posts.count == 1)
    #expect(model.notice == nil)
  }
}

struct CommunityMutationHTTPTests {
  @Test(arguments: [400, 401, 404, 500])
  func mutationErrorsAreClassified(status: Int) async throws {
    let client = makeCommunityApi { request in
      (Data(), try makeHTTPResponse(for: request, statusCode: status))
    }
    let expected: CommunityError = status == 401 ? .unauthorized : status < 500 ? .rejected(status) : .outcomeUnknown
    await #expect(throws: expected) {
      try await client.edit(id: 42, text: .init(markdown: "Text"), credentials: .init(accountID: 7, token: "test"))
    }
    await #expect(throws: expected) {
      try await client.delete(id: 42, credentials: .init(accountID: 7, token: "test"))
    }
  }

  @Test func editMatchesContractAndDecodesTheSavedPost() async throws {
    let client = makeCommunityApi { request in
      #expect(request.url?.path == "/community/42/edit")
      #expect(request.httpMethod == "POST")
      #expect(request.value(forHTTPHeaderField: "X-User-Id") == "7")
      #expect(request.value(forHTTPHeaderField: "X-Token") == "test-token")
      let data = try #require(request.httpBody)
      let body = try JSONDecoder().decode(EditBody.self, from: data)
      #expect(body.rich.value.markdown == "**Текст**\n")
      return (try communityPostJSON(markdown: "Сохранено", edited: true), try makeHTTPResponse(for: request, statusCode: 200))
    }
    let post = try await client.edit(
      id: 42, text: .init(markdown: "**Текст**\n"), credentials: .init(accountID: 7, token: "test-token"))
    #expect(post.text == "Сохранено")
    #expect(post.edited)
  }

  @Test func editEncodesMentionAsUserID() async throws {
    let client = makeCommunityApi { request in
      let body = try JSONDecoder().decode(EditBody.self, from: #require(request.httpBody))
      #expect(body.rich.value.markdown == "Hi ![](friendly://entity?id=0)")
      #expect(body.rich.value.entities["0"]?.type == "mention")
      #expect(body.rich.value.entities["0"]?.userId == 7)
      return (try communityPostJSON(markdown: body.rich.value.markdown, edited: true, mentions: true),
              try makeHTTPResponse(for: request, statusCode: 200))
    }
    let rich = CommunityRichText(
      markdown: "Hi ![](friendly://entity?id=0)",
      entities: ["0": .mention(.init(id: 7, accessHash: "hash", nickname: "Alex"))]
    )
    let post = try await client.edit(id: 42, text: rich, credentials: .init(accountID: 7, token: "test"))
    #expect(post.rich == rich)
  }

  @Test func deleteMatchesContract() async throws {
    let client = makeCommunityApi { request in
      #expect(request.url?.path == "/community/42/delete")
      #expect(request.httpMethod == "POST")
      #expect(request.httpBody == nil)
      #expect(request.value(forHTTPHeaderField: "X-Token") == "test-token")
      return (Data(), try makeHTTPResponse(for: request, statusCode: 200))
    }
    try await client.delete(id: 42, credentials: .init(accountID: 7, token: "test-token"))
  }

  private struct EditBody: Decodable {
    struct Rich: Decodable { let markdown: String; let entities: [String: Entity] }
    struct Entity: Decodable { let type: String; let userId: Int64 }
    struct Field: Decodable { let value: Rich }
    let rich: Field
  }
}

@MainActor
private final class MutationTestState {
  var calls = 0
  var current = true
  var editedText: String?
  var deletedID: Int64?
  var voidCompletion: CheckedContinuation<Void, Never>?
  var pageCompletion: CheckedContinuation<CommunityPage, Never>?
  var started: CheckedContinuation<Void, Never>?
  private var requests = 0

  func incrementCalls() { calls += 1 }
  func recordEditedText(_ text: String) { editedText = text }
  func recordDeletedID(_ id: Int64) { deletedID = id }

  func nextRequest() -> Int {
    requests += 1
    return requests
  }

  func waitForVoidCompletion() async {
    await withCheckedContinuation { continuation in
      voidCompletion = continuation
      started?.resume()
    }
  }

  func waitForPageCompletion() async -> CommunityPage {
    await withCheckedContinuation { continuation in
      pageCompletion = continuation
      started?.resume()
    }
  }
}

private extension CommunityMutationTests {
  private func publishLocally(
    in model: CommunityViewModel,
    descriptor: PostDescriptor = .init(id: 42, accessHash: "hash")
  ) async {
    await model.didPublish(
      descriptor,
      submission: .init(rich: .init(markdown: "Опубликован")),
      warning: nil
    )
    model.stop()
  }

  private func post(ownerID: Int64 = 7) throws -> CommunityPost {
    .published(.init(
      descriptor: .init(id: 42, accessHash: "post-hash"), text: "**Исходный**",
      owner: .init(id: ownerID, accessHash: "owner-hash", nickname: "Автор"),
      date: Date(timeIntervalSince1970: 1_790_159_400), edited: false
    ))
  }

  private var drafts: CommunityDrafts {
    CommunityDrafts(load: { nil }, save: { _ in Issue.record("Mutation must not write a new-post draft") }, remove: { Issue.record("Mutation must not remove a new-post draft") })
  }

  private func service(
    list: @escaping @Sendable (String?) async throws -> CommunityPage = { _ in .init(data: [], nextId: nil) },
    edit: @escaping @Sendable (Int64, String) async throws -> Void = { _, _ in },
    delete: @escaping @Sendable (Int64) async throws -> Void = { _ in }
  ) -> CommunityService {
    var service = CommunityService()
    service.publish = { _ in throw CommunityError.unavailable }
    service.list = list
    service.edit = { id, rich in
      try await edit(id, rich.markdown)
      return .published(.init(
        descriptor: .init(id: id, accessHash: "post-hash"), rich: rich,
        owner: .init(id: 7, accessHash: "owner-hash", nickname: "Автор"),
        date: Date(timeIntervalSince1970: 1_790_159_400), edited: true
      ))
    }
    service.delete = delete
    return service
  }

}
