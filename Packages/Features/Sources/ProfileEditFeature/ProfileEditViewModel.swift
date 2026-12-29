import Dependencies
import Models
import Observation
import ProfileFormFeature
import ProfileFormService

@MainActor @Observable
final class ProfileEditViewModel {
  enum Destination: Hashable, Identifiable {
    case emailBinding, discard, unlinkEmail
    var id: Self { self }
  }

  let form: ProfileFormViewModel
  private let profile: ProfileInfo
  @ObservationIgnored @Dependency(ProfileFormService.self) private var service
  private let onComplete: () -> Void
  private var operation: Operation = .idle
  private var destination: Destination?
  private var hasStarted = false
  private(set) var email: String?
  private(set) var saveFailed = false
  private(set) var unlinkFailed = false

  init(profile: ProfileInfo, onComplete: @escaping () -> Void) {
    self.profile = profile
    self.onComplete = onComplete
    self.form = ProfileFormViewModel(profile: profile)
  }

  var isSaving: Bool { operation == .saving }
  var isUnlinking: Bool { operation == .unlinking }
  var isBusy: Bool { operation != .idle || form.isImportingAvatar }
  var blocksInteractiveDismissal: Bool { isBusy || form.hasChanges }
  var canSave: Bool { !isBusy && form.hasChanges && !form.hasInvalidInput }
  var navigationDestination: Destination? {
    get { destination == .emailBinding ? destination : nil }
    set { if destination == .emailBinding { destination = nil } }
  }
  var asksToDiscard: Bool {
    get { destination == .discard }
    set { if !newValue, destination == .discard { destination = nil } }
  }
  var asksToUnlink: Bool {
    get { destination == .unlinkEmail }
    set { if !newValue, destination == .unlinkEmail { destination = nil } }
  }

  func start() {
    guard !hasStarted else { return }
    hasStarted = true
    form.start()
    email = profile.email
  }

  func close() {
    guard !isBusy else { return }
    if form.hasChanges { destination = .discard }
    else { onComplete() }
  }

  func discard() { onComplete() }

  func save() async {
    guard canSave, let submission = form.prepareSubmission() else { return }
    operation = .saving
    saveFailed = false
    defer { operation = .idle }
    do {
      try await service.updateProfile(profile: submission)
      try Task.checkCancellation()
      onComplete()
    } catch is CancellationError {
      return
    } catch { saveFailed = true }
  }

  func editEmail() {
    guard !isBusy else { return }
    destination = .emailBinding
  }

  func emailLinked(_ email: String) { self.email = email }
  func finishEmail() { destination = nil }

  func requestUnlink() {
    guard !isBusy, email != nil else { return }
    destination = .unlinkEmail
  }

  func unlinkEmail() async {
    guard !isBusy, email != nil else { return }
    destination = nil
    operation = .unlinking
    unlinkFailed = false
    defer { operation = .idle }
    do {
      try await service.unlinkEmail()
      try Task.checkCancellation()
      email = nil
    } catch is CancellationError {
      return
    } catch { unlinkFailed = true }
  }
}

private extension ProfileEditViewModel {
  private enum Operation { case idle, saving, unlinking }
}
