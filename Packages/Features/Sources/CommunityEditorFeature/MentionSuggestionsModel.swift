import CommunityProfileService
import CommunityService
import Dependencies
import Foundation
import Observation

@MainActor @Observable
final class MentionSuggestionsModel {
  enum State {
    case loading
    case results([CommunityPost.Owner])
    case failed
  }

  @ObservationIgnored @Dependency(CommunityProfileService.self) private var profiles
  private var session: CommunitySession?
  private var state = State.loading

  func start(_ session: CommunitySession) {
    guard self.session != session else { return }
    self.session = session
    state = .loading
  }

  func load() async {
    guard let session else { return }
    if case .results = state { return }
    state = .loading
    do {
      let friends = try await profiles.mentionCandidates(session: session)
      guard !Task.isCancelled, self.session == session else { return }
      state = .results(friends)
    } catch {
      guard !Task.isCancelled, self.session == session else { return }
      state = .failed
    }
  }

  func matches(_ query: String) -> State {
    guard case let .results(friends) = state, !query.isEmpty else { return state }
    return .results(friends.filter { $0.nickname.localizedCaseInsensitiveContains(query) })
  }

  func user(id: Int64) -> CommunityPost.Owner? {
    guard case let .results(friends) = state else { return nil }
    return friends.first { $0.id == id }
  }

  func avatarURL(for user: CommunityPost.Owner) -> URL? {
    user.avatar.map(profiles.avatarURL)
  }
}
