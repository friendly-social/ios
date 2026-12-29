import CommunityService
import Dependencies
import Models
import Observation

@MainActor @Observable
package final class PostPagination {
  @ObservationIgnored @Dependency(CommunityService.self) private var service
  private let profile: ProfileSelection?
  private var generation = 0
  package private(set) var nextID: String?
  package private(set) var isLoading = false
  package private(set) var failedPage: Page?
  package private(set) var hasMoreThanOnePage = false

  package enum Page { case first, next }

  package init(profile: ProfileSelection?) {
    self.profile = profile
  }

  package func invalidate() {
    generation += 1
    isLoading = false
    failedPage = nil
  }

  package func load<Row: Sendable>(
    _ page: Page,
    current: [CommunityPost],
    pending: [CommunityPost],
    prepare: ([CommunityPost]) async throws -> [Row]
  ) async throws -> (rows: [Row], pending: [CommunityPost])? {
    guard !Task.isCancelled, page == .first || (!isLoading && nextID != nil) else { return nil }
    generation += 1
    let request = generation
    isLoading = true
    failedPage = nil
    defer { if generation == request { isLoading = false } }
    do {
      let cursor = page == .next ? nextID : nil
      let received = try await fetch(cursor)
      guard request == generation, !Task.isCancelled else { return nil }
      let ids = Set(received.data.map(\.id))
      let remaining = pending.filter { !ids.contains($0.id) }
      let candidates = (page == .next ? current : remaining) + received.data
      let rows = try await prepare(PostListPage.visiblePosts(in: candidates, page: received.data))
      guard request == generation, !Task.isCancelled else { return nil }
      nextID = cursor == received.nextId ? nil : received.nextId
      hasMoreThanOnePage = page == .next
      return (rows, remaining)
    } catch {
      guard request == generation, !Task.isCancelled else { return nil }
      failedPage = page
      throw error
    }
  }
}

private extension PostPagination {
  private func fetch(_ cursor: String?) async throws -> CommunityPage {
    guard let profile else { return try await service.list(cursor) }
    do {
      return try await service.authorPosts(profile: profile, cursor: cursor)
    } catch CommunityError.rejected(404) where cursor == nil {
      return CommunityPage(data: [], nextId: nil)
    }
  }
}
