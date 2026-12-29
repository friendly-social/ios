import Dependencies
import Models
@testable import ProfileEditFeature
@testable import ProfileFormFeature
import ProfileFormService
import Testing

@MainActor
struct ProfileEditLifecycleTests {
  @Test func returningFromEmailBindingDoesNotResetEmailOrTheProfileDraft() throws {
    let profile = try makeProfile()
    let model = ProfileEditViewModel(profile: profile, onComplete: {})
    model.start()
    model.form.updateName("Updated name")
    model.editEmail()
    model.emailLinked("tester@example.com")
    model.finishEmail()
    model.start()
    #expect(model.email == "tester@example.com")
    #expect(model.form.name == "Updated name")
    #expect(model.form.hasChanges)
  }

  @Test func failedSaveKeepsTheDraftAndAllowsRetry() async throws {
    let profile = try makeProfile()
    var completed = false
    let model = withDependencies {
      $0[ProfileFormService.self].updateProfile = { submission in
        #expect(submission.nickname.string == "Updated name")
        #expect(submission.description.string == "Updated bio")
        throw Failure.offline
      }
    } operation: { ProfileEditViewModel(profile: profile) { completed = true } }
    model.start()
    model.form.updateName("Updated name")
    model.form.editor.loadSource("Updated bio")
    await model.save()
    #expect(!completed)
    #expect(model.saveFailed)
    #expect(model.canSave)
    #expect(model.form.description == "Updated bio")
    model.close()
    #expect(model.asksToDiscard)
    model.asksToDiscard = false
    #expect(model.form.hasChanges)
  }

  @Test func failedUnlinkPreservesTheEmailAndUnsavedEdits() async throws {
    let profile = try makeProfile()
    let model = withDependencies {
      $0[ProfileFormService.self].unlinkEmail = { throw Failure.offline }
    } operation: { ProfileEditViewModel(profile: profile, onComplete: {}) }
    model.start()
    model.emailLinked("tester@example.org")
    model.form.updateName("Draft")
    model.requestUnlink()
    #expect(model.asksToUnlink)
    await model.unlinkEmail()
    #expect(model.unlinkFailed)
    #expect(model.email == "tester@example.org")
    #expect(model.form.name == "Draft")
    #expect(model.canSave)
  }
}

private extension ProfileEditLifecycleTests {
  enum Failure: Error { case offline }

  func makeProfile() throws -> ProfileInfo {
    ProfileInfo(
      avatarUrl: nil,
      nickname: try Nickname("Name"),
      description: try UserDescription("About"),
      interests: [],
      socialUrl: nil,
      email: nil
    )
  }
}
