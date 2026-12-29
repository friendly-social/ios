import CommunityService
import Foundation
import Sharing

@MainActor
package final class PostReadState {
  private struct Receipt: Sendable {
    let marker: Int64
    let time: ContinuousClock.Instant
  }

  @Shared private var receipts: [PostDescriptor: Receipt]
  private var lastRefresh = ContinuousClock.Instant.now

  package init(accountID: Int64, sessionID: String) {
    _receipts = Shared(wrappedValue: [:], .inMemory("postReads.\(accountID).\(sessionID)"))
  }

  package func markRead(_ descriptor: PostDescriptor, through marker: Int64) {
    $receipts.withLock { values in
      if let previous = values[descriptor], previous.marker > marker { return }
      if values[descriptor] == nil, values.count >= Constants.capacity,
         let oldest = values.min(by: { $0.value.time < $1.value.time })?.key {
        values.removeValue(forKey: oldest)
      }
      values[descriptor] = Receipt(marker: marker, time: .now)
    }
  }

  package func refreshed(since start: ContinuousClock.Instant) {
    lastRefresh = start
  }

  package func applyingReads(to post: CommunityPost) -> CommunityPost {
    guard let marker = post.newUnreadID, let receipt = receipts[post.descriptor],
          receipt.time > lastRefresh, marker <= receipt.marker else { return post }
    var result = post
    result.newUnreadID = nil
    return result
  }
}

private enum Constants {
  static let capacity = 512
}
