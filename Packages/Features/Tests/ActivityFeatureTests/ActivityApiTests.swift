import ActivityApi
@testable import ActivityApiLive
import ActivityService
@testable import ActivityServiceLive
import CommunityService
import CustomDump
import Dependencies
import Foundation
import Networking
import Testing

struct ActivityApiTests {
  @Test func decodesBackendReplyAndSendsSessionHeaders() async throws {
    let api = makeAPI { request in
      #expect(request.url?.path == "/activity/list/45")
      #expect(request.value(forHTTPHeaderField: "X-User-Id") == "7")
      #expect(request.value(forHTTPHeaderField: "X-Token") == "token")
      return .init(data: Data(payload.utf8), statusCode: 200)
    }
    let page = try await api.list("45", credentials)
    #expect(page.nextID == "42")
    #expect(page.events.count == 1)
    #expect(page.events.first?.post?.descriptor == .init(id: 30, accessHash: "reply-hash"))
    #expect(page.events.first?.post?.owner?.nickname == "Аня")
    guard case let .published(post)? = page.events.first?.post else { Issue.record("Expected post"); return }
    expectNoDifference(post.rich.entities["0"], .mention(.init(id: 9, accessHash: "hash", nickname: "Kai")))
    #expect(page.events.first?.post?.owner?.avatar?.id == 90)
    #expect(page.events.first?.isRead == false)
  }

  @Test func decodesMentionWithItsAuthorAndPreview() async throws {
    let body = payload.replacingOccurrences(of: "new_reply", with: "mention")
    let api = makeAPI { _ in .init(data: Data(body.utf8), statusCode: 200) }
    let page = try await api.list(nil, credentials)
    let event = try #require(page.events.first)
    guard case let .mention(post) = event.content else {
      Issue.record("Expected mention")
      return
    }
    #expect(event.owner?.nickname == "Аня")
    #expect(event.post == post)
    #expect(post.isPrivate)
    #expect(event.isRead == false)
    let preview = ActivityPreview.parts(post.rich, accountID: 9)
    #expect(preview.map(\.text).joined() == "Привет @Kai")
  }

  @Test(arguments: [false, true])
  func decodesNewUnreadIndicator(hasNew: Bool) async throws {
    let api = makeAPI { request in
      expectNoDifference(request.url?.path, "/activity/unreads/new")
      expectNoDifference(request.httpMethod, "GET")
      expectNoDifference(request.value(forHTTPHeaderField: "X-Token"), "token")
      let body = hasNew ? #"{"type":"some","activityId":42}"# : #"{"type":"none"}"#
      return .init(data: Data(body.utf8), statusCode: 200)
    }
    let result = try await api.hasNewUnreads(credentials)
    expectNoDifference(result, hasNew)
  }

  @Test func acknowledgementAcceptsEmptyResponseAndSendsSessionHeaders() async throws {
    let api = makeAPI { request in
      expectNoDifference(request.url?.path, "/activity/unreads/acknowledge")
      expectNoDifference(request.httpMethod, "POST")
      expectNoDifference(request.value(forHTTPHeaderField: "X-User-Id"), "7")
      expectNoDifference(request.value(forHTTPHeaderField: "X-Token"), "token")
      #expect(request.httpBody == nil)
      return .init(data: Data(), statusCode: 200)
    }
    try await api.acknowledgeUnreads(credentials)
  }

  @Test func unreadIndicatorRejectsUnknownResponseInsteadOfClearingBadge() async {
    let api = makeAPI { _ in
      .init(data: Data(#"{"type":"future"}"#.utf8), statusCode: 200)
    }
    await #expect(throws: (any Error).self) { try await api.hasNewUnreads(credentials) }
  }

  @Test func readAcceptsEmptySuccessfulResponse() async throws {
    let api = makeAPI { request in
      #expect(request.httpMethod == "POST")
      #expect(request.url?.path == "/activity/read/42")
      return .init(data: Data(), statusCode: 200)
    }
    try await api.markRead(42, credentials)
  }

  @Test func unauthorizedResponseIsMappedToContractError() async {
    let api = makeAPI { _ in .init(data: Data(), statusCode: 401) }
    await #expect(throws: CommunityError.unauthorized) { try await api.list(nil, credentials) }
  }

  @Test(arguments: [false, true])
  func decodesIndirectRepliesWithTheirDiscussionDestination(postDeleted: Bool) async throws {
    let postPayload = postDeleted ? deletedIndirectPost : plainIndirectPost
    let body = """
    {"data":[{"type":"indirect_replies","id":42,"instant":"2026-10-11T10:00:00Z","isRead":false,
      "post":\(postPayload),"commonDenominator":{"type":"deleted","id":20,"accessHash":"discussion-hash",
      "instant":"2026-10-11T09:00:00Z","replyPreviews":[],"newUnreadId":30}}],"nextId":null}
    """
    let api = makeAPI { _ in .init(data: Data(body.utf8), statusCode: 200) }
    let page = try await api.list(nil, credentials)
    let event = try #require(page.events.first)
    guard case let .indirectReplies(post, commonDenominator) = event.content else {
      Issue.record("Expected indirect replies")
      return
    }
    expectNoDifference(post.id, 30)
    expectNoDifference(post.text, postDeleted ? nil : "Привет")
    expectNoDifference(commonDenominator, .init(id: 20, accessHash: "discussion-hash"))
  }

  @Test(arguments: [false, true])
  func decodesFriendRequestsWithoutRequiringAPost(isMutual: Bool) async throws {
    let body = requestPayload.replacingOccurrences(of: "false", with: String(isMutual))
    let api = makeAPI { _ in .init(data: Data(body.utf8), statusCode: 200) }
    let page = try await api.list(nil, credentials)
    let event = try #require(page.events.first)
    let from = CommunityPost.Owner(id: 8, accessHash: "user-hash", nickname: "Аня")
    let expected: ActivityEvent.Content = isMutual
      ? .friendRequestAccepted(from: from)
      : .friendRequest(from: from)
    expectNoDifference(event.content, expected)
    #expect(event.post == nil)
  }

  @Test func unknownEventWithoutReplyIsSkippedWithoutLosingCursor() async throws {
    let api = makeAPI { _ in .init(data: Data(unknownPayload.utf8), statusCode: 200) }
    let page = try await api.list(nil, credentials)
    #expect(page.events.isEmpty)
    expectNoDifference(page.nextID, "next")
  }

  @Test(arguments: ["new_reply", "mention", "indirect_replies", "new_request"])
  func knownEventMissingRequiredContentFails(type: String) async {
    let body = unknownPayload.replacingOccurrences(of: "future", with: type)
    let api = makeAPI { _ in .init(data: Data(body.utf8), statusCode: 200) }
    await #expect(throws: ActivityError.invalidResponse) { try await api.list(nil, credentials) }
  }

  @Test func textPreviewOmitsMarkdownSyntaxAndDoesNotRenderImages() {
    let rich = CommunityRichText(markdown: "**Hello** ![mountains](https://example.com/a.png)")
    let preview = ActivityPreview.parts(rich, accountID: 1)
    #expect(preview == [.init(text: "Hello mountains")])
  }

  @Test func previewHighlightsTheAccountIDAndPreservesPlainAtNames() {
    let reader = CommunityPost.Owner(id: 1, accessHash: "reader", nickname: "Alice")
    let other = CommunityPost.Owner(id: 2, accessHash: "other", nickname: "Alice")
    let rich = CommunityRichText(
      markdown: "Hi ![](friendly://entity?id=0),   meet ![](friendly://entity?id=1). @Alice",
      entities: ["0": .mention(reader), "1": .mention(other)])
    #expect(ActivityPreview.parts(rich, accountID: 1) == [
      .init(text: "Hi "),
      .init(text: "@Alice", style: .currentUserMention),
      .init(text: ", meet "),
      .init(text: "@Alice", style: .mention),
      .init(text: ". @Alice"),
    ])
  }

  @Test(arguments: [233, 234, 237])
  func keepsOnlyWholeMentionsAtTheCharacterLimit(prefixLength: Int) {
    let prefix = String(repeating: "a", count: prefixLength)
    var builder = ActivityPreviewBuilder()
    builder.append(prefix + " ", style: .plain)
    builder.append("@Alice", style: .currentUserMention)
    let expected: [ActivityEvent.PreviewPart] = prefixLength == 233
      ? [.init(text: prefix + " "), .init(text: "@Alice", style: .currentUserMention)]
      : [.init(text: prefix + "…")]
    #expect(builder.parts == expected)
  }
}

private extension ActivityApiTests {
  private var credentials: ActivityCredentials { .init(accountID: 7, token: "token") }

  private func makeAPI(
    _ response: @escaping @Sendable (URLRequest) async throws -> HTTPResponse
  ) -> ActivityApi {
    let transport = HTTPTransport(data: response, upload: { _, _ in throw ActivityError.unavailable })
    let client = HTTPClient(baseURL: URL(string: "https://example.com")!, transport: transport)
    return withDependencies { $0[HTTPClient.self] = client } operation: { ActivityApi.liveValue }
  }
}

private let payload = #"""
{"data":[{"type":"new_reply","id":42,"instant":"2026-10-11T10:00:00.123456789Z","isRead":false,
"post":{"private":true,
"id":30,"accessHash":"reply-hash","instant":"2026-10-11T10:00:00Z",
"rich":{"markdown":"**Привет** ![](friendly://entity?id=0)",
"entities":{"0":{"type":"mention","user":{"id":9,"accessHash":"hash","nickname":"Kai"}}}},
"edited":false,
"owner":{"id":8,"accessHash":"user-hash","nickname":"Аня","avatar":{"id":90,"accessHash":"avatar-hash"}},
"replyPreviews":[],"newUnreadId":null}}],"nextId":"42"}
"""#

private let plainIndirectPost = #"""
{"type":"plain","id":30,"accessHash":"reply-hash","instant":"2026-10-11T10:00:00Z",
"rich":{"markdown":"Привет","entities":{}},"owner":{"id":8,"accessHash":"user-hash","nickname":"Аня"},
"edited":false,"replyPreviews":[],"newUnreadId":null}
"""#

private let deletedIndirectPost = #"""
{"type":"deleted","id":30,"accessHash":"reply-hash","instant":"2026-10-11T10:00:00Z",
"replyPreviews":[],"newUnreadId":null}
"""#

private let unknownPayload = #"""
{"data":[{"type":"future","id":1,"instant":"2026-10-11T10:00:00Z","isRead":false}],"nextId":"next"}
"""#

private let requestPayload = #"""
{"data":[{"type":"new_request","id":43,"instant":"2026-10-11T10:00:00Z","isRead":true,
"from":{"id":8,"accessHash":"user-hash","nickname":"Аня"},"isMutual":false}]}
"""#
