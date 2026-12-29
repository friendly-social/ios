import Dependencies
import Foundation
import Models
import PhotosUI
@testable import ProfileFormFeature
import ProfileFormService
import SwiftUI
import Testing

@MainActor
struct ProfileAvatarTests {
  @Test func failedImportKeepsThePreviousAvatarAndDraft() async throws {
    let profile = try originalProfile()
    var service = ProfileFormService()
    service.importAvatar = { _ in throw ImportFailure.expected }
    let model = withDependencies {
      $0[ProfileFormService.self] = service
    } operation: { ProfileFormViewModel(profile: profile) }
    model.start()
    await model.importAvatar(PhotosPickerItem(itemIdentifier: "generated-fixture"))
    #expect(model.avatarImportFailed)
    #expect(model.avatarURL == profile.avatarUrl)
    #expect(model.previewAvatarData == nil)
    #expect(!model.hasChanges)
    #expect(!model.isImportingAvatar)
  }

  @Test func uploadedPhotoRemainsADraftUntilTheParentSaves() async throws {
    let descriptor = FileDescriptor(
      id: FileId(42),
      accessHash: try FileAccessHash(String(repeating: "a", count: 256))
    )
    let preview = Data([1, 2, 3])
    var service = ProfileFormService()
    service.importAvatar = { _ in .init(previewData: preview, descriptor: descriptor) }
    let profile = try originalProfile()
    let model = withDependencies {
      $0[ProfileFormService.self] = service
    } operation: { ProfileFormViewModel(profile: profile) }
    model.start()
    await model.importAvatar(PhotosPickerItem(itemIdentifier: "generated-fixture"))
    #expect(model.hasChanges)
    #expect(model.previewAvatarData == preview)
    guard case let .uploaded(avatar) = try #require(model.prepareSubmission()).avatar else {
      Issue.record("Uploaded avatar was not included in the draft")
      return
    }
    #expect(avatar.id.int64 == 42)
    model.removeAvatar()
    guard case .removed = try #require(model.prepareSubmission()).avatar else {
      Issue.record("Removing the avatar did not produce an explicit removal")
      return
    }
  }
}

private extension ProfileAvatarTests {
  private enum ImportFailure: Error { case expected }

  private func originalProfile() throws -> ProfileInfo {
    .init(
      avatarUrl: URL(string: "https://example.org/avatar.jpg"),
      nickname: try Nickname("Name"),
      description: try UserDescription("About"),
      interests: [],
      socialUrl: nil,
      email: nil
    )
  }
}
