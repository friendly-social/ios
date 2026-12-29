import DependenciesMacros
import Foundation
import Models
import PhotosUI
import SwiftUI

@DependencyClient
public struct ProfileFormService: Sendable {
  public var importAvatar: @Sendable (
    _ selection: PhotosPickerItem
  ) async throws -> UploadedProfileAvatar
  public var signUp: @Sendable (_ profile: ProfileFormSubmission) async throws -> Void
  public var updateProfile: @Sendable (_ profile: ProfileFormSubmission) async throws -> Void
  public var unlinkEmail: @Sendable () async throws -> Void
}

public struct ProfileFormSubmission: Sendable {
  public let nickname: Nickname
  public let description: UserDescription
  public let interests: [Interest]
  public let avatar: ProfileAvatarChange
  public let socialLink: SocialLink?

  public init(
    nickname: Nickname,
    description: UserDescription,
    interests: [Interest],
    avatar: ProfileAvatarChange,
    socialLink: SocialLink?
  ) {
    self.nickname = nickname
    self.description = description
    self.interests = interests
    self.avatar = avatar
    self.socialLink = socialLink
  }
}

public struct UploadedProfileAvatar: Sendable {
  public let previewData: Data
  public let descriptor: FileDescriptor

  public init(previewData: Data, descriptor: FileDescriptor) {
    self.previewData = previewData
    self.descriptor = descriptor
  }
}
