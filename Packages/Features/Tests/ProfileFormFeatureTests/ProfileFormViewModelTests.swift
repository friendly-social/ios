@testable import CommunityEditorFeature
import Foundation
@testable import LinkEditorFeature
import Models
@testable import ProfileFormFeature
import Testing

@MainActor
struct ProfileFormViewModelTests {
  @Test func expandedBioShowsItsCounterWithTheServersLargerLimit() {
    let model = makeForm()
    #expect(model.editor.characterLimit == UserDescription.maxLength)
    #expect(model.editor.showsCharacterCount)
  }

  @Test func loadingAProfileDoesNotCreateUnsavedChangesWhenItsNameNeedsNormalization() throws {
    let profile = ProfileInfo(
      avatarUrl: nil,
      nickname: try Nickname("  Alex\n\t  N  "),
      description: try UserDescription("About"),
      interests: [],
      socialUrl: nil,
      email: nil
    )
    let model = ProfileFormViewModel(profile: profile)
    model.start()
    #expect(model.name == "Alex N")
    #expect(!model.hasChanges)
    model.nameFocusChanged(false)
    #expect(!model.hasChanges)
  }

  @Test func normalizesNameDuringTypingAndOnSubmission() throws {
    let model = makeForm()
    model.updateName("  Alex\n\t  N  ")
    #expect(model.name == "Alex N ")
    model.nameFocusChanged(false)
    #expect(model.name == "Alex N")
    model.editor.loadSource("About **this** person\n\nSecond paragraph.")
    let submission = try #require(model.prepareSubmission())
    #expect(submission.nickname.string == "Alex N")
    #expect(submission.description.string == "About **this** person\n\nSecond paragraph.")
  }

  @Test func commasCommitCompletedInterestsAndKeepTheLastOneEditable() throws {
    let model = validForm()
    model.updateInterest(" cinema, music, cinema, , Tea ")
    #expect(model.interests == ["cinema", "music"])
    #expect(model.interest == "Tea ")
    let submission = try #require(model.prepareSubmission())
    #expect(submission.interests.map(\.string) == ["cinema", "music", "Tea"])
    #expect(model.interest.isEmpty)
  }

  @Test func aTrailingCommaCommitsEveryInterestAndSkipsCaseInsensitiveDuplicates() {
    let model = makeForm()
    model.updateInterest(" Swift, swift, SWIFT, cats,")
    #expect(model.interests == ["Swift", "cats"])
    #expect(model.interest.isEmpty)
  }

  @Test func invalidBatchIsAtomicAndKeepsItsInput() {
    let model = validForm()
    let input = "cinema," + String(repeating: "🙂", count: 33) + ",tea"
    model.updateInterest(input)
    #expect(model.interests.isEmpty)
    #expect(model.interest == input)
    #expect(model.interestError == .tooLong)
    #expect(model.hasInvalidInput)
    #expect(model.prepareSubmission() == nil)
  }

  @Test func limitHidesTheInputAndRemovalRestoresIt() {
    let model = makeForm()
    model.updateInterest((0..<99).map { "Interest \($0)" }.joined(separator: ",") + ",")
    #expect(model.interests.count == 99)
    model.updateInterest("Last,Extra")
    #expect(model.interestError == .tooMany)
    #expect(model.interests.count == 99)
    model.updateInterest("Last,")
    #expect(!model.canAddMoreInterests)
    model.removeInterest("Last")
    #expect(model.canAddMoreInterests)
    #expect(model.interests.count == 99)
  }

  @Test func removingAnInterestRevalidatesAnOverflowingPendingBatch() {
    let model = makeForm()
    model.updateInterest((0..<99).map { "Interest \($0)" }.joined(separator: ",") + ",")
    model.updateInterest("One,Two,Three")
    model.removeInterest("Interest 0")
    #expect(model.interestError == .tooMany)
    #expect(model.hasInvalidInput)
    model.removeInterest("Interest 1")
    #expect(model.interestError == nil)
    #expect(!model.hasInvalidInput)
  }

  @Test func limitsUseUTF16AndPreserveOverlongInput() {
    let model = validForm()
    let name = String(repeating: "🙂", count: 128)
    model.updateName(name)
    #expect(model.prepareSubmission() != nil)
    model.updateName(name + "🙂")
    #expect(model.name == name + "🙂")
    #expect(model.validationError == .nameTooLong)
    #expect(model.prepareSubmission() == nil)
    model.updateName("Name")
    model.editor.loadSource(String(repeating: "🙂", count: UserDescription.maxLength / 2 + 1))
    #expect(model.validationError == .bioTooLong)
    #expect(model.prepareSubmission() == nil)
  }

  @Test func websiteIsAppliedExplicitlyAndCancelPreservesTheOriginal() throws {
    let model = validForm()
    model.openWebsiteEditor()
    model.websiteEditor?.updateAddress("example.org")
    model.cancelWebsiteEditing()
    #expect(model.website.isEmpty)
    model.openWebsiteEditor()
    model.websiteEditor?.updateAddress("example.org")
    model.websiteEditor?.apply()
    #expect(model.website == "https://example.org")
    #expect(try #require(model.prepareSubmission()).socialLink?.string == "https://example.org")
    model.openWebsiteEditor()
    model.websiteEditor?.remove()
    #expect(model.website.isEmpty)
  }

  @Test func invalidSavedWebsiteBlocksSubmissionUntilCorrected() throws {
    let profile = ProfileInfo(
      avatarUrl: nil,
      nickname: try Nickname("Name"),
      description: try UserDescription("About"),
      interests: [],
      socialUrl: try #require(URL(string: "https://example.com/foo.")),
      email: nil
    )
    let model = ProfileFormViewModel(profile: profile)
    model.start()
    model.updateName("New name")
    #expect(!model.hasInvalidInput)
    #expect(model.validationError == nil)
    #expect(model.prepareSubmission() == nil)
    #expect(model.validationError == .websiteInvalid)
    model.openWebsiteEditor()
    model.websiteEditor?.updateAddress("https://example.com/foo")
    model.websiteEditor?.apply()
    #expect(model.validationError == nil)
    let submission = try #require(model.prepareSubmission())
    #expect(submission.nickname.string == "New name")
    #expect(submission.socialLink?.string == "https://example.com/foo")
  }

  @Test func doubleSpaceDoesNotInsertAPeriodIntoNamesOrInterests() {
    let model = makeForm()
    model.updateName("Mira ")
    model.updateName(model.normalizedNameEdit(in: NSRange(location: 4, length: 1), with: ". "))
    #expect(model.name == "Mira ")
    model.updateName(model.normalizedNameEdit(in: NSRange(location: 5, length: 0), with: " Willow"))
    #expect(model.name == "Mira Willow")
    model.updateInterest("old ")
    model.updateInterest(
      model.normalizedInterestEdit(in: NSRange(location: 3, length: 1), with: ". ")
    )
    #expect(model.interest == "old ")
    model.updateInterest(
      model.normalizedInterestEdit(in: NSRange(location: 4, length: 0), with: "cameras,")
    )
    #expect(model.interests == ["old cameras"])
  }

  @Test func anUnchangedAvatarIsNotSentAsRemoval() throws {
    let model = validForm()
    guard case .unchanged = try #require(model.prepareSubmission()).avatar else {
      Issue.record("Unchanged avatar was serialized as a change")
      return
    }
  }
}

private extension ProfileFormViewModelTests {
  private func makeForm() -> ProfileFormViewModel {
    let model = ProfileFormViewModel()
    model.start()
    return model
  }

  private func validForm() -> ProfileFormViewModel {
    let model = makeForm()
    model.updateName("Name")
    model.editor.loadSource("About this person")
    return model
  }
}
