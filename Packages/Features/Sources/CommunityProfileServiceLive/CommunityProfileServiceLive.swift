import AccountSessionService
import AccountStorageService
import CommunityProfileService
import CommunityService
import Dependencies
import FilesApi
import Foundation
import FriendsApi
import Models
import ProfileApi

struct CommunityProfileServiceLive: Sendable {
  @Dependency(AccountStorageService.self) private var storage
  @Dependency(AccountSessionService.self) private var accountSession
  @Dependency(FilesApi.self) private var filesApi
  @Dependency(FriendsApi.self) private var friendsApi
  @Dependency(ProfileApi.self) private var profileApi

  func currentSession() -> CommunitySession? {
    guard let authorization = try? storage.loadAuthorization() else { return nil }
    return .init(
      accountID: authorization.id.int64, token: authorization.token.string,
      sessionID: CommunitySessionKey.make(authorization.token.string))
  }

  func isCurrentSession(_ session: CommunitySession) -> Bool {
    guard let authorization = try? storage.loadAuthorization() else { return false }
    return session.matches(authorization)
  }

  func cachedOwner(_ session: CommunitySession) -> CommunityPost.Owner? {
    (try? storage.loadCommunityProfile(session.accountID)).map(communityOwner(from:))
  }

  func mentionCandidates(_ session: CommunitySession) async throws -> [CommunityPost.Owner] {
    let authorization = try storage.loadAuthorization()
    guard session.matches(authorization) else { throw CancellationError() }
    let network = try await friendsApi.networkDetails(authorization)
    try Task.checkCancellation()
    guard isCurrentSession(session) else { throw CancellationError() }
    return network.friends.map(communityOwner(from:))
  }

  func loadOwner(_ session: CommunitySession) async throws -> CommunityPost.Owner {
    guard let authorization = try? storage.loadAuthorization(),
          session.matches(authorization) else {
      throw CommunityError.unauthorized
    }
    do {
      let user = try await profileApi.usersDetails(
        authorization, authorization.id, authorization.accessHash)
      guard isCurrentSession(session) else { throw CancellationError() }
      let owner = communityOwner(from: user)
      try? storage.saveCommunityProfile(cachedProfile(from: owner))
      return owner
    } catch {
      if case ProfileApi.UserDetailsError.unauthorized = error {
        throw CommunityError.unauthorized
      }
      throw error
    }
  }

  func avatarURL(_ avatar: CommunityPost.Owner.Avatar) -> URL {
    filesApi.downloadURL(.init(id: avatar.id, accessHash: avatar.accessHash))
  }

  func clearSession() { accountSession.clearAuthorization() }
}

private extension CommunityProfileServiceLive {
  private func communityOwner(from user: UserDetails) -> CommunityPost.Owner {
    .init(
      id: user.id.int64,
      accessHash: user.accessHash.string,
      nickname: user.nickname.string,
      avatar: user.avatar.map { .init(id: $0.id.int64, accessHash: $0.accessHash.string) }
    )
  }

  private func cachedProfile(from owner: CommunityPost.Owner) -> CachedAccountProfile {
    CachedAccountProfile(
      id: owner.id,
      accessHash: owner.accessHash,
      nickname: owner.nickname,
      avatarID: owner.avatar?.id,
      avatarAccessHash: owner.avatar?.accessHash
    )
  }

  private func communityOwner(from profile: CachedAccountProfile) -> CommunityPost.Owner {
    let avatar = profile.avatarID.flatMap { id in
      profile.avatarAccessHash.map { CommunityPost.Owner.Avatar(id: id, accessHash: $0) }
    }
    return .init(
      id: profile.id, accessHash: profile.accessHash,
      nickname: profile.nickname, avatar: avatar
    )
  }
}

private extension CommunitySession {
  func matches(_ authorization: Authorization) -> Bool {
    accountID == authorization.id.int64 && token == authorization.token.string
  }
}
