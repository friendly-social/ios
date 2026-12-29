import CommunityApi
import CommunityRichTextCoding
import CommunityService
import Dependencies
import Foundation
import Networking
import OSLog

public struct CommunityApiLive: Sendable {
  private static let logger = Logger(subsystem: "ly.getfriend.community", category: "HTTP")
  @Dependency(HTTPClient.self) private var client

  public func publish(
    _ rich: CommunityRichText,
    isPrivate: Bool = false,
    replyTo: CommunityReplyTarget? = nil,
    credentials: CommunityCredentials
  ) async throws -> PostDescriptor {
    struct Body: Encodable {
      let rich: CommunityRichTextPayload
      let replyTo: CommunityReplyTarget?
      let `private`: Bool?
    }
    var request = request(path: "community", method: .post, credentials: credentials)
    let body = Body(rich: .init(rich), replyTo: replyTo, private: replyTo == nil ? isPrivate : nil)
    try request.encode(body)
    do {
      let response = try await perform(request)
      return try client.decode(response)
    } catch let error as CommunityError {
      throw error
    } catch {
      // The server might already have committed the post, including on cancellation.
      throw CommunityError.outcomeUnknown
    }
  }

  func share(post: PostDescriptor, credentials: CommunityCredentials) async throws {
    try await shareAction("share", post: post, credentials: credentials)
  }

  func unshare(post: PostDescriptor, credentials: CommunityCredentials) async throws {
    try await shareAction("unshare", post: post, credentials: credentials)
  }

  public func edit(
    id: Int64,
    text: CommunityRichText,
    credentials: CommunityCredentials
  ) async throws -> CommunityPost {
    struct Field: Encodable { let value: CommunityRichTextPayload }
    struct Body: Encodable { let rich: Field }
    var request = request(path: "community/\(id)/edit", method: .post, credentials: credentials)
    try request.encode(Body(rich: Field(value: .init(text))))
    do {
      let response = try await perform(request)
      let post = try client.decode(CommunityPostResponse.self, from: response).post
      guard case .published = post, post.id == id else { throw CommunityError.outcomeUnknown }
      return post
    } catch let error as CommunityError {
      throw error
    } catch {
      throw CommunityError.outcomeUnknown
    }
  }

  public func delete(id: Int64, credentials: CommunityCredentials) async throws {
    let request = request(path: "community/\(id)/delete", method: .post, credentials: credentials)
    try await mutate(request)
  }

  public func list(cursor: String?, credentials: CommunityCredentials) async throws -> CommunityPage {
    let path = cursor.map { "community/list/\($0)" } ?? "community/list"
    return try await page(path: path, credentials: credentials)
  }

  func authorPosts(
    id: Int64,
    accessHash: String,
    cursor: String?,
    credentials: CommunityCredentials
  ) async throws -> CommunityPage {
    let path = "community/from/\(id)/\(accessHash)"
    return try await page(path: cursor.map { "\(path)/\($0)" } ?? path, credentials: credentials)
  }

  public func details(_ descriptor: PostDescriptor, credentials: CommunityCredentials) async throws -> CommunityPostDetails {
    let path = "community/2/\(descriptor.id)/\(descriptor.accessHash)"
    let response = try await perform(request(path: path, credentials: credentials))
    let decoded: CommunityPostDetailsResponse = try client.decode(response)
    return decoded.details
  }

  public func markRead(_ descriptor: PostDescriptor, credentials: CommunityCredentials) async throws {
    let path = "community/\(descriptor.id)/\(descriptor.accessHash)/read"
    _ = try await perform(request(path: path, method: .post, credentials: credentials))
  }

  public func replies(
    to descriptor: PostDescriptor, cursor: String, credentials: CommunityCredentials
  ) async throws -> CommunityReplyPage {
    let request = request(
      path: "community/\(descriptor.id)/\(descriptor.accessHash)/replies2/\(cursor)", credentials: credentials)
    let response = try await perform(request)
    let decoded: CommunityReplyPageResponse = try client.decode(response)
    return decoded.page
  }
}

private extension CommunityApiLive {
  private func page(path: String, credentials: CommunityCredentials) async throws -> CommunityPage {
    let request = request(path: path, credentials: credentials)
    Self.logger.debug("Community list: request started")
    let response = try await perform(request)
    do {
      let decoded: CommunityPageResponse = try client.decode(response)
      let page = decoded.page
      Self.logger.debug("Community list: decoded \(page.data.count) posts")
      return page
    } catch {
      logPageError(error)
      throw error
    }
  }

  private func logPageError(_ error: any Error) {
    switch error {
    case let DecodingError.keyNotFound(key, context):
      let path = context.codingPath.map(\.stringValue).joined(separator: ".")
      let missing = key.stringValue
      Self.logger.error("Missing key \(missing, privacy: .private): \(path, privacy: .private)")
    case let DecodingError.typeMismatch(_, context),
         let DecodingError.valueNotFound(_, context),
         let DecodingError.dataCorrupted(context):
      let path = context.codingPath.map(\.stringValue).joined(separator: ".")
      Self.logger.error("Post decoding failure at \(path, privacy: .private)")
    default:
      Self.logger.error("Unexpected post decoding error")
    }
  }

  private func shareAction(
    _ action: String, post: PostDescriptor, credentials: CommunityCredentials
  ) async throws {
    let request = request(
      path: "community/\(post.id)/\(post.accessHash)/\(action)", method: .post,
      credentials: credentials)
    try await mutate(request)
  }

  private func mutate(_ request: HTTPClient.Request) async throws {
    do {
      _ = try await perform(request)
    } catch let error as CommunityError {
      throw error
    } catch {
      throw CommunityError.outcomeUnknown
    }
  }

  private func request(
    path: String,
    method: HTTPClient.Method = .get,
    credentials: CommunityCredentials
  ) -> HTTPClient.Request {
    HTTPClient.Request(
      path: path,
      method: method,
      headers: [
        "Content-Type": "application/json",
        "X-Token": credentials.token,
        "X-User-Id": String(credentials.accountID)
      ],
      cachePolicy: .reloadIgnoringLocalCacheData
    )
  }

  private func perform(_ request: HTTPClient.Request) async throws -> HTTPResponse {
    let response: HTTPResponse
    do {
      response = try await client.send(request)
    } catch {
      Self.logger.error("Community transport failure: code \((error as NSError).code)")
      throw error
    }
    let bytes = response.data
    Self.logger.debug("Community HTTP status \(response.statusCode), bytes \(bytes.count)")
    switch response.statusCode {
    case 200..<300: return response
    case 401: throw CommunityError.unauthorized
    case 400..<500: throw CommunityError.rejected(response.statusCode)
    default: throw CommunityError.outcomeUnknown
    }
  }
}
