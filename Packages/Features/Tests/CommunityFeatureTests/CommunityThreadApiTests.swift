import AccountStorageService
import CommunityApi
import CommunityApiLive
@testable import CommunityFeature
import CommunityService
import CommunityServiceLive
import Dependencies
import Foundation
import Models
import Networking
import Testing

@MainActor
struct CommunityThreadApiTests {
  @Test(arguments: [false, true])
  func sharingEligibilityRequiresPublicRootFromAnotherAuthor(isPrivate: Bool) {
    let owner = CommunityPost.Owner(id: 3, accessHash: "hash", nickname: "Author")
    let post = CommunityPost.published(.init(
      descriptor: .init(id: 1, accessHash: "hash"), rich: .init(markdown: "Text"),
      isPrivate: isPrivate, owner: owner, date: .now, edited: false
    ))
    #expect(post.canShare(viewerID: 7, isRoot: true) == !isPrivate)
    #expect(!post.canShare(viewerID: 3, isRoot: true))
    #expect(!post.canShare(viewerID: nil, isRoot: true))
    #expect(!post.canShare(viewerID: 7, isRoot: false))
  }

  @Test func shareThenUnshareUpdatesRowsAndCallbacks() async throws {
    let viewer = CommunityPost.Owner(id: 7, accessHash: "viewer", nickname: "Viewer")
    let author = CommunityPost.Owner(id: 3, accessHash: "author", nickname: "Author")
    let root = CommunityPost.published(.init(
      descriptor: .init(id: 1, accessHash: "hash"), rich: .init(markdown: "Text"),
      owner: author, date: .now, edited: false
    ))
    var service = CommunityService()
    service.markRead = { _ in }
    service.details = { _ in
      .init(post: root, upstream: [], replies: .init(data: [], nextId: nil))
    }
    service.share = { _ in }
    service.unshare = { _ in }
    var updates: [CommunityPost] = []
    let model = makeDetailModel(
      post: root, service: service, currentUser: { viewer }, onMutation: { updates.append($0) }
    )
    defer { model.stop() }
    await model.load()
    await model.toggleShare()
    #expect(model.isShared)
    #expect(updates.count == 1)
    if case let .published(value) = updates.first {
      #expect(value.sharedBy == [viewer])
    } else {
      Issue.record("Expected a published post")
    }
    await model.toggleShare()
    #expect(!model.isShared)
    #expect(updates.count == 2)
    if case let .published(value) = updates.last {
      #expect(value.sharedBy.isEmpty)
    } else {
      Issue.record("Expected an unshared post")
    }
  }

  @Test func repostIsPrependedAndUndoKeepsOtherPeopleInOrder() async throws {
    let viewer = CommunityPost.Owner(id: 7, accessHash: "me", nickname: "Me")
    let root = sharedRoot(count: 2)
    var service = CommunityService()
    service.markRead = { _ in }
    service.share = { _ in }
    service.unshare = { _ in }
    service.details = { _ in
      .init(post: root, upstream: [], replies: .init(data: [], nextId: nil))
    }
    let model = makeDetailModel(post: root, service: service, currentUser: { viewer })
    defer { model.stop() }
    await model.load()
    await model.toggleShare()
    guard case let .published(shared) = model.post else {
      Issue.record("Missing post")
      return
    }
    #expect(shared.sharedBy.map(\.id) == [7, 100, 101])
    await model.toggleShare()
    #expect(model.post == root)
  }

  @Test func missingViewerInFullPreviewIsFoundOnNextProfilePage() async throws {
    let root = sharedRoot(count: 10)
    var service = CommunityService()
    service.markRead = { _ in }
    service.details = { _ in
      .init(post: root, upstream: [], replies: .init(data: [], nextId: nil))
    }
    service.authorPosts = { selection, cursor in
      #expect(selection == .current)
      if cursor == nil { return .init(data: [], nextId: "older") }
      #expect(cursor == "older")
      return .init(data: [root], nextId: nil)
    }
    service.unshare = { descriptor in #expect(descriptor == root.descriptor) }
    let model = makeDetailModel(post: root, service: service)
    defer { model.stop() }
    await model.load()
    #expect(model.isShared)
    await model.toggleShare()
    #expect(!model.isShared)
    #expect(model.post == root)
  }

  @Test func repeatedProfileCursorDoesNotLoop() async throws {
    var service = CommunityService()
    service.authorPosts = { _, _ in .init(data: [], nextId: "repeated") }
    let root = sharedRoot(count: 10)
    service.markRead = { _ in }
    service.details = { _ in
      .init(post: root, upstream: [], replies: .init(data: [], nextId: nil))
    }
    let model = makeDetailModel(post: root, service: service)
    defer { model.stop() }
    await model.load()
    #expect(!model.isShared)
    #expect(!model.isSharing)
  }

  @Test func lateShareDoesNotReplaceTheSelectedPost() async throws {
    let author = CommunityPost.Owner(id: 3, accessHash: "author", nickname: "Author")
    let viewer = CommunityPost.Owner(id: 7, accessHash: "viewer", nickname: "Viewer")
    let root = CommunityPost.published(.init(
      descriptor: .init(id: 1, accessHash: "hash"), rich: .init(markdown: "Text"),
      owner: author, date: .now, edited: false
    ))
    let gate = ShareGate()
    var service = CommunityService()
    service.markRead = { _ in }
    service.details = { _ in
      .init(post: root, upstream: [], replies: .init(data: [], nextId: nil))
    }
    service.share = { _ in await gate.wait() }
    var updates: [CommunityPost] = []
    let model = makeDetailModel(
      post: root, service: service, currentUser: { viewer }, onMutation: { updates.append($0) }
    )
    defer { model.stop() }
    await model.load()
    let task = Task { await model.toggleShare() }
    await gate.started()
    let other = post(2)
    model.select(other)
    await gate.finish()
    await task.value
    #expect(model.post.id == other.id)
    #expect(updates.map(\.id) == [root.id])
  }

  @Test func successfulShareCanBeUndoneEvenWhenTheFollowUpReadFails() async throws {
    let owner = CommunityPost.Owner(id: 3, accessHash: "author", nickname: "Author")
    let root = CommunityPost.published(.init(
      descriptor: .init(id: 1, accessHash: "hash"), rich: .init(markdown: "Post"),
      owner: owner, date: .now, edited: false
    ))
    var service = CommunityService()
    service.markRead = { _ in }
    service.share = { _ in }
    service.unshare = { _ in }
    service.details = { _ in throw CommunityError.unavailable }
    let initial = CommunityPostDetails(
      post: root, upstream: [], replies: .init(data: [], nextId: nil))
    let model = makeDetailModel(post: root, service: service, initialDetails: initial)
    defer { model.stop() }
    await model.load()
    await model.toggleShare()
    #expect(model.isShared)
    #expect(model.mutationError == nil)
    await model.toggleShare()
    #expect(!model.isShared)
  }

  @Test func shareFailureIsReportedAndAllowsRetry() async throws {
    let author = CommunityPost.Owner(id: 3, accessHash: "author", nickname: "Author")
    let root = CommunityPost.published(.init(
      descriptor: .init(id: 1, accessHash: "hash"), rich: .init(markdown: "Text"),
      owner: author, date: .now, edited: false
    ))
    var service = CommunityService()
    service.markRead = { _ in }
    service.details = { _ in
      .init(post: root, upstream: [], replies: .init(data: [], nextId: nil))
    }
    service.share = { _ in throw CommunityError.rejected(403) }
    let model = makeDetailModel(post: root, service: service)
    defer { model.stop() }
    await model.load()
    await model.toggleShare()
    #expect(model.mutationError != nil)
    #expect(!model.isSharing)
  }

  @Test func shareAndUnshareUseAuthenticatedPostRoutes() async throws {
    let server = ThreadHTTPFixture()
    let service = try makeService(server: server)
    let descriptor = post(1).descriptor
    try await service.share(post: descriptor)
    try await service.unshare(post: descriptor)
    #expect(await server.paths == [
      "/community/1/hash-1/share", "/community/1/hash-1/unshare"
    ])
  }

  @Test func consecutiveRepliesReachHTTPWithCorrectParentsAndLoadAsThread() async throws {
    let server = ThreadHTTPFixture()
    let service = try makeService(server: server)
    let model = makeDetailModel(post: post(1), service: service)
    defer { model.stop() }
    await model.load()
    try await publish("**First**", in: model)
    try await publish("Second", in: model)
    #expect(await server.publications == [
      .init(parentID: 1, accessHash: "hash-1", text: "**First**"),
      .init(parentID: 2, accessHash: "hash-2", text: "Second")
    ])
    #expect(model.post.id == 3 && model.upstream.map(\.id) == [1, 2])
    model.select(post(1))
    await model.load()
    #expect(model.replyGroups.map { $0.rows.map(\.id) } == [[2, 3]])
    #expect(model.nextID == "3")
    await model.loadMore()
    #expect(model.replyGroups.map { $0.rows.map(\.id) } == [[2, 3], [4, 5], [6]])
    #expect(model.nextID == nil)
    #expect(await server.paths.contains("/community/1/hash-1/replies2/3"))
  }

  @Test func sameAuthorSiblingRepliesStaySeparate() async throws {
    let server = ThreadHTTPFixture()
    let service = try makeService(server: server)
    let page = try await service.replies(post(1).descriptor, "2")
    guard case let .single(first) = page.data[0], case let .single(second) = page.data[1] else {
      Issue.record("Sibling replies were grouped locally")
      return
    }
    #expect(first.owner == second.owner)
    #expect(first.rich?.entities["0"] == .mention(.init(id: 7, accessHash: "hash", nickname: "Alex")))
    #expect(first.id == 2 && second.id == 3)
  }

  @Test(arguments: ["empty", "unknown"])
  func invalidReplyPayloadIsRejected(cursor: String) async throws {
    let service = try makeService(server: ThreadHTTPFixture())
    await #expect(throws: DecodingError.self) {
      try await service.replies(post(1).descriptor, cursor)
    }
  }
}

private extension CommunityThreadApiTests {
  private func publish(_ text: String, in model: CommunityPostDetailViewModel) async throws {
    let composer = try #require(model.replyComposer)
    await composer.restore()
    composer.editor.loadSource(text)
    composer.textChanged()
    await composer.publish()
    #expect(composer.published != nil)
  }

  private func sharedRoot(count: Int) -> CommunityPost {
    let users = (0..<count).map { offset in
      CommunityPost.Owner(id: Int64(100 + offset), accessHash: "user", nickname: "Friend")
    }
    return .published(.init(
      descriptor: .init(id: 1, accessHash: "hash"),
      rich: .init(markdown: "Post"),
      owner: .init(id: 3, accessHash: "owner", nickname: "Author"),
      date: .now,
      edited: false,
      sharedBy: users
    ))
  }

  private func makeService(server: ThreadHTTPFixture) throws -> CommunityService {
    let token = String(repeating: "t", count: Token.length)
    let authorization = try Authorization(
      token: Token(token), id: UserId(7),
      accessHash: UserAccessHash(String(repeating: "a", count: UserAccessHash.length)))
    var storage = AccountStorageService()
    storage.loadAuthorization = { authorization }
    let transport = HTTPTransport(
      data: { try await server.respond(to: $0) },
      upload: { _, _ in throw CommunityError.unavailable })
    let client = HTTPClient(baseURL: URL(string: "https://example.com")!, transport: transport)
    let api = withDependencies { $0[HTTPClient.self] = client } operation: { CommunityApi.live() }
    return withDependencies {
      $0[AccountStorageService.self] = storage
      $0[CommunityApi.self] = api
    } operation: { CommunityService.live() }
  }
}

private actor ThreadHTTPFixture {
  struct Publication: Equatable, Sendable {
    let parentID: Int64
    let accessHash: String
    let text: String
  }

  private(set) var publications: [Publication] = []
  private(set) var paths: [String] = []

  func respond(to request: URLRequest) throws -> HTTPResponse {
    let url = try #require(request.url)
    #expect(url.host == "example.com")
    #expect(request.value(forHTTPHeaderField: "X-User-Id") == "7")
    #expect(request.value(forHTTPHeaderField: "X-Token") == String(repeating: "t", count: Token.length))
    paths.append(url.path)
    if url.path.hasSuffix("/share") || url.path.hasSuffix("/unshare") {
      #expect(request.httpMethod == "POST")
      return HTTPResponse(data: Data(), statusCode: 200)
    }
    if url.path == "/community" { return try publish(request) }
    if url.path.hasSuffix("/read") {
      #expect(request.httpMethod == "POST")
      return HTTPResponse(data: Data(), statusCode: 200)
    }
    #expect(request.httpMethod == "GET")
    if url.path.contains("/replies2/") { return try page(cursor: url.lastPathComponent) }
    let parts = url.pathComponents
    #expect(parts.count == 5 && parts[1] == "community" && parts[2] == "2")
    let id = try #require(Int64(parts[3]))
    #expect(parts[4] == "hash-\(id)")
    return try details(id)
  }

  private func publish(_ request: URLRequest) throws -> HTTPResponse {
    #expect(request.httpMethod == "POST")
    let bytes = try #require(request.httpBody)
    let body = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
    let reply = try #require(body["replyTo"] as? [String: Any])
    let parent = try #require(reply["post"] as? [String: Any])
    let rich = try #require(body["rich"] as? [String: Any])
    #expect(reply["continueThread"] as? Bool == (parent["id"] as? Int64 != 1))
    #expect((rich["entities"] as? [String: Any])?.isEmpty == true)
    publications.append(try Publication(
      parentID: #require(parent["id"] as? Int64),
      accessHash: #require(parent["accessHash"] as? String), text: #require(rich["markdown"] as? String)))
    let id = Int64(publications.count + 1)
    return try response(communityPostPayload(id: id, accessHash: "hash-\(id)", markdown: publications.last?.text ?? ""))
  }

  private func details(_ id: Int64) throws -> HTTPResponse {
    let replies: [[String: Any]] = id == 1 && publications.count == 2
      ? [["type": "thread", "thread": [payload(2), payload(3)]]] : []
    var page: [String: Any] = ["data": replies, "nextId": NSNull()]
    if !replies.isEmpty { page["nextId"] = "3" }
    return try response(["post": payload(id), "upstream": (1..<id).map(payload), "replies": page])
  }

  private func page(cursor: String) throws -> HTTPResponse {
    let data: [[String: Any]]
    switch cursor {
    case "3": data = [
      ["type": "thread", "thread": [payload(4), payload(5)]],
      ["type": "single", "post": payload(6)]
    ]
    case "2": data = [
      ["type": "single", "post": payload(2)], ["type": "single", "post": payload(3)]
    ]
    case "empty": data = [["type": "thread", "thread": []]]
    case "unknown": data = [["type": "unexpected"]]
    default: throw CommunityError.unavailable
    }
    return try response(["data": data, "nextId": NSNull()])
  }

  private func payload(_ id: Int64) -> [String: Any] {
    let markdown = "Post \(id) ![](friendly://entity?id=0)"
    var post = communityPostPayload(id: id, accessHash: "hash-\(id)", markdown: markdown, mentions: true)
    post["type"] = "plain"
    post["sharedBy"] = [["id": 51, "nickname": "Alex", "accessHash": "test-share"]]
    return post
  }

  private func response(_ object: [String: Any]) throws -> HTTPResponse {
    HTTPResponse(data: try JSONSerialization.data(withJSONObject: object), statusCode: 200)
  }
}

private func post(_ id: Int64) -> CommunityPost {
  .awaitingDetails(.init(descriptor: .init(id: id, accessHash: "hash-\(id)"), text: "Post \(id)"))
}

private actor ShareGate {
  private var pending: CheckedContinuation<Void, Never>?
  private var starting: CheckedContinuation<Void, Never>?

  func wait() async {
    await withCheckedContinuation {
      pending = $0
      starting?.resume()
      starting = nil
    }
  }

  func started() async {
    if pending != nil { return }
    await withCheckedContinuation { starting = $0 }
  }

  func finish() {
    pending?.resume()
    pending = nil
  }
}
