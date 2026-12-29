import AccountSessionService
import AccountStorageService
import Dependencies
import FilesApi
import Foundation
import FriendsApi
import Models
import ProfileApi
import ProfileService

struct ProfileServiceLive: Sendable {
  @Dependency(FilesApi.self) private var filesApi
  @Dependency(FriendsApi.self) private var friendsApi
  @Dependency(ProfileApi.self) private var profileApi
  @Dependency(AccountStorageService.self) private var storage
  @Dependency(AccountSessionService.self) private var accountSession

  func loadProfile(_ selection: ProfileSelection) async throws -> LoadedProfile? {
    let authorization = try storage.loadAuthorization()
    let (id, accessHash) = selection.identity(for: authorization)
    let details = try await profileApi.usersDetailsWithFriends(authorization, id, accessHash)
    guard try isCurrent(authorization) else { return nil }
    let user = details.user
    let info = ProfileInfo(
      avatarUrl: user.avatar.map { filesApi.downloadURL(for: $0) }, nickname: user.nickname,
      description: user.description, interests: user.interests,
      socialUrl: user.socialLink.flatMap { URL(string: $0.string) }, email: user.email,
      isFrozen: user.isFrozen
    )
    let relationship = relationship(of: details, viewer: authorization.id)
    return LoadedProfile(info: info, relationship: relationship)
  }

  func loadFriends() async throws -> [FriendSummary]? {
    let authorization = try storage.loadAuthorization()
    let details = try await friendsApi.networkDetails(authorization)
    guard try isCurrent(authorization) else { return nil }
    return details.friends.map(friendSummary)
  }

  func requestFriend(id: UserId, accessHash: UserAccessHash) async throws {
    let authorization = try storage.loadAuthorization()
    try await friendsApi.friendsRequest(authorization, id, accessHash)
  }

  func declineFriend(id: UserId, accessHash: UserAccessHash) async throws {
    let authorization = try storage.loadAuthorization()
    try await friendsApi.friendsDecline(authorization, id, accessHash)
  }

  func signOut() {
    accountSession.clearAuthorization()
  }
}

private extension ProfileServiceLive {
  private func isCurrent(_ authorization: Authorization) throws -> Bool {
    try Task.checkCancellation()
    let current = try storage.loadAuthorization()
    return current.id == authorization.id && current.token == authorization.token
  }

  private func relationship(
    of details: ProfileDetails,
    viewer: UserId
  ) -> LoadedProfile.Relationship {
    guard viewer != details.user.id else { return .own }
    return .other(
      friendship: details.friendship, commonFriends: details.commonFriends.map(friendSummary))
  }

  private func friendSummary(_ user: UserDetails) -> FriendSummary {
    FriendSummary(user, avatarURL: filesApi.downloadURL(for:))
  }
}
