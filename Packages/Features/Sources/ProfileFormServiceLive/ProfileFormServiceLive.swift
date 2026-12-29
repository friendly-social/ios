import AccountStorageService
import AuthApi
import Dependencies
import FilesApi
import Foundation
import Models
import PhotosUI
import ProfileApi
import ProfileFormService
import PushRegistrationService
import SwiftUI
import UIKit

struct ProfileFormServiceLive: Sendable {
  @Dependency(AuthApi.self) private var authApi
  @Dependency(FilesApi.self) private var filesApi
  @Dependency(ProfileApi.self) private var profileApi
  @Dependency(AccountStorageService.self) private var storage
  @Dependency(PushRegistrationService.self) private var pushRegistration

  @concurrent
  func importAvatar(_ item: PhotosPickerItem) async throws -> UploadedProfileAvatar {
    guard let data = try await item.loadTransferable(type: Data.self) else {
      throw ProfileFormError.invalidImage
    }
    try Task.checkCancellation()
    let preview = try avatarPreview(data)
    let descriptor = try await uploadAvatar(preview)
    return .init(previewData: preview, descriptor: descriptor)
  }

  func signUp(_ profile: ProfileFormSubmission) async throws {
    let avatar: FileDescriptor?
    if case let .uploaded(descriptor) = profile.avatar { avatar = descriptor }
    else { avatar = nil }
    let authorization = try await authApi.authGenerate(
      profile.nickname,
      profile.description,
      profile.interests,
      avatar,
      profile.socialLink
    )
    try storage.saveAuthorization(authorization)
    pushRegistration.refresh()
  }

  func updateProfile(_ profile: ProfileFormSubmission) async throws {
    let authorization = try storage.loadAuthorization()
    try await profileApi.usersEdit(
      authorization: authorization,
      nickname: profile.nickname,
      description: profile.description,
      interests: profile.interests,
      avatar: profile.avatar,
      socialLink: profile.socialLink
    )
  }

  func unlinkEmail() async throws {
    let authorization = try storage.loadAuthorization()
    try await authApi.emailUnlink(authorization)
  }
}

private extension ProfileFormServiceLive {
  private func avatarPreview(_ data: Data) throws -> Data {
    guard let image = UIImage(data: data),
      let compressed = image.resize(maxDimension: Constants.avatarDimension)
        .jpegData(compressionQuality: Constants.avatarQuality)
    else { throw ProfileFormError.invalidImage }
    return compressed
  }

  private func uploadAvatar(_ data: Data) async throws -> FileDescriptor {
    guard try storage.hasAuthorization() else { return try await filesApi.upload(data) }
    let authorization = try storage.loadAuthorization()
    let credentials = FilesApi.UploadCredentials(
      accountID: authorization.id.int64,
      token: authorization.token.string
    )
    let descriptor = try await filesApi.uploadAuthorized(data, credentials)
    try Task.checkCancellation()
    guard let current = try? storage.loadAuthorization(),
      current.id == authorization.id, current.token == authorization.token
    else { throw CancellationError() }
    return descriptor
  }
}

private enum ProfileFormError: Error {
  case invalidImage
}

private enum Constants {
  static let avatarDimension: CGFloat = 256
  static let avatarQuality = 0.7
}
