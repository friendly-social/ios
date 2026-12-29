import Dependencies
import FeedApi
import Foundation
import Models
import Networking
import UserDetailsCoding

struct FeedApiLive: Sendable {
  @Dependency(HTTPClient.self) private var client

  func queue(_ authorization: Authorization) async throws -> FeedQueue {
    let request = HTTPClient.Request(
      path: "feed/queue",
      headers: [
        "Cache-Control": "no-cache",
        "Content-Type": "application/json",
        "X-Token": authorization.token.string,
        "X-User-Id": String(authorization.id.int64),
      ],
      cachePolicy: .reloadIgnoringLocalCacheData)
    do {
      let response = try await client.send(request)
      if response.statusCode == 401 { throw FeedApi.Error.unauthorized }
      guard response.statusCode == 200 else {
        throw FeedApi.Error.serverError(statusCode: response.statusCode)
      }
      let body: FeedQueueResponse = try client.decode(response)
      return FeedQueue(entries: try body.entries.map { try $0.domain() })
    } catch let error as FeedApi.Error {
      throw error
    } catch {
      throw FeedApi.Error.ioError(error)
    }
  }
}

private struct FeedQueueResponse: Decodable {
  let entries: [Entry]

  struct Entry: Decodable {
    let isRequest: Bool
    let isExtendedNetwork: Bool
    let commonFriends: [UserDetailsDTO]
    let details: UserDetailsDTO

    func domain() throws -> FeedQueue.Entry {
      try FeedQueue.Entry(
        isRequest: isRequest,
        isExtendedNetwork: isExtendedNetwork,
        commonFriends: commonFriends.map { try $0.userDetails() },
        details: details.userDetails())
    }
  }
}
