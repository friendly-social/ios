import Dependencies
import Observation
import ProfileFormFeature
import ProfileFormService

@MainActor @Observable
final class ProfileRegistrationViewModel {
  enum Destination { case discard }

  let form: ProfileFormViewModel
  @ObservationIgnored @Dependency(ProfileFormService.self) private var service
  private let onComplete: () -> Void
  private let onClose: () -> Void
  private var destination: Destination?
  private(set) var isSubmitting = false
  private(set) var submissionFailed = false

  init(onComplete: @escaping () -> Void, onClose: @escaping () -> Void) {
    self.onComplete = onComplete
    self.onClose = onClose
    form = ProfileFormViewModel()
  }

  var isBusy: Bool { isSubmitting || form.isImportingAvatar }
  var canSubmit: Bool { !isBusy && !form.hasInvalidInput }
  var blocksInteractiveDismissal: Bool { isBusy || form.hasChanges }
  var asksToDiscard: Bool {
    get { destination != nil }
    set { if !newValue { destination = nil } }
  }

  func start() { form.start() }

  func close() {
    guard !isBusy else { return }
    if form.hasChanges { destination = .discard }
    else { onClose() }
  }

  func discard() { onClose() }

  func submit() async {
    guard canSubmit, let submission = form.prepareSubmission() else { return }
    isSubmitting = true
    submissionFailed = false
    defer { isSubmitting = false }
    do {
      try await service.signUp(profile: submission)
      try Task.checkCancellation()
      onComplete()
    } catch is CancellationError {
      return
    } catch { submissionFailed = true }
  }
}
