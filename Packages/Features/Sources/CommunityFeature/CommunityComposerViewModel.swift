import CommunityDraftService
import CommunityEditorFeature
import CommunityMarkdownService
import CommunityProfileService
import CommunityService
import Dependencies
import Foundation
import ImageService
import Observation
import SwiftNavigation

@MainActor @Observable
public final class CommunityComposerViewModel: Identifiable {
  public typealias PublicationHandler = (
    PostDescriptor, CommunityPostSubmission, LocalizedStringResource?
  ) async -> Void

  public let id = UUID()
  public let editor = CommunityEditorViewModel(source: "")
  private(set) var isPrivate = false
  public private(set) var isReady = false
  public private(set) var published: PostDescriptor?
  public private(set) var publicationError: LocalizedStringResource?
  public private(set) var draftError: LocalizedStringResource?
  public private(set) var draftSaved = false
  public private(set) var showsSavedNotice = false
  public private(set) var requiresRetryConfirmation = false
  public var needsRetryConfirmation = false
  @ObservationIgnored @Dependency(CommunityService.self) private var service
  @ObservationIgnored @Dependency(CommunityProfileService.self) private var profileService
  @ObservationIgnored @Dependency(CommunityDraftService.self) private var draftService
  @ObservationIgnored @Dependency(\.continuousClock) private var clock
  private var operation = ComposerOperation.idle
  private var drafts: CommunityDrafts?
  private var isCurrentSession: () -> Bool = { false }
  private var onUnauthorized: () -> Void
  @ObservationIgnored private var saveTask: Task<Void, Never>?
  private var actionTask: Task<Void, Never>?
  @ObservationIgnored private var noticeTask: Task<Void, Never>?
  @ObservationIgnored private var restoreTask: Task<Void, Never>?
  @ObservationIgnored private var editorObservation: ObserveToken?
  private let onPublished: PublicationHandler
  @ObservationIgnored private var observedPost = CommunityPostSubmission(rich: .init(markdown: ""))
  @ObservationIgnored private var observedCursor: Int?
  private let continuesThread: () async throws -> Bool
  private let replyTarget: PostDescriptor?
  private let suppressDraft: (String) -> Bool
  private let didSaveDraft: (String) -> Void

  public init(
    replyTo target: PostDescriptor? = nil,
    continuesThread: @escaping () async throws -> Bool = { false },
    suppressDraft: @escaping (String) -> Bool = { _ in false },
    didSaveDraft: @escaping (String) -> Void = { _ in },
    onUnauthorized: @escaping () -> Void,
    onPublished: @escaping PublicationHandler = { _, _, _ in }
  ) {
    self.replyTarget = target
    self.continuesThread = continuesThread
    self.suppressDraft = suppressDraft
    self.didSaveDraft = didSaveDraft
    self.onUnauthorized = onUnauthorized
    self.onPublished = onPublished
  }

  @discardableResult
  public func start() -> Bool {
    if drafts != nil { return isCurrentSession() }
    guard let session = profileService.currentSession() else { return false }
    editor.start(session: session)
    let profile = profileService
    let draftService = draftService
    let isCurrent: @Sendable () -> Bool = { profile.isCurrentSession(session) }
    var drafts = replyTarget.map {
      draftService.replyDrafts($0, session.accountID, session.sessionID, isCurrent)
    } ?? draftService.postDrafts(session.accountID, session.sessionID, isCurrent)
    drafts = observingDrafts(drafts)
    self.drafts = drafts
    editorObservation = observe { @MainActor [weak self] in self?.textChanged() }
    isCurrentSession = isCurrent
    let callback = onUnauthorized
    onUnauthorized = {
      profile.clearSession()
      callback()
    }
    return true
  }

  @ObservationIgnored @Dependency(ImageService.self) private var images

  func avatarData(for avatar: CommunityPost.Owner.Avatar) async -> Data? {
    try? await images.load(profileService.avatarURL(avatar))
  }

  var showsPrivacyControl: Bool {
    replyTarget == nil && (!editor.richText.entities.isEmpty || isPrivate)
  }

  func setPrivate(_ value: Bool) {
    guard showsPrivacyControl, isReady, operation == .idle else { return }
    isPrivate = value
    textChanged()
  }

  var needsPrivateRecipient: Bool {
    isPrivate && editor.richText.entities.isEmpty
  }

  public var canPublish: Bool {
    !needsPrivateRecipient && isReady && operation == .idle && published == nil
      && editor.canPublish && isCurrentSession()
  }

  public var isPublishing: Bool { operation == .publishing }

  public var isPerformingAction: Bool { actionTask != nil || operation == .discarding }

  public var title: LocalizedStringResource { replyTarget == nil ? .composerTitle : .postReply }

  var plainText: String? {
    if case let .plainText(text) = draftService.replyDraft(editor.markdown) { return text }
    return nil
  }

  func setPlainText(_ text: String) {
    guard isReady, operation == .idle else { return }
    editor.loadSource(MarkdownLiteral.encode(text))
    editor.restoreCursor(nil)
    textChanged()
  }

  public func restore() async {
    guard !isReady, let drafts else { return }
    if let restoreTask { await restoreTask.value; return }
    let task = Task { [weak self] in
      guard let self else { return }
      await restoreDraft(drafts)
    }
    restoreTask = task
    await task.value
    restoreTask = nil
  }

  public func textChanged() {
    guard isReady, operation == .idle, published == nil, isCurrentSession() else { return }
    let post = submission
    let cursor = draftCursor
    let contentChanged = post != observedPost
    guard contentChanged || cursor != observedCursor else { return }
    observedPost = post
    observedCursor = cursor
    if contentChanged {
      hideSavedNotice()
      draftSaved = false
    }
    scheduleSave(post, cursor: cursor, showsNotice: contentChanged)
  }

  @discardableResult
  public func flushDraft() async -> Bool {
    guard isReady, operation != .discarding, published == nil, isCurrentSession() else { return published != nil }
    let previous = saveTask
    previous?.cancel()
    let task = Task { [weak self] in
      await previous?.value
      guard let self else { return }
      await saveCurrentDraft()
    }
    saveTask = task
    await task.value
    return isCurrentSession() && draftError == nil
  }

  public func publish(confirmedRetry: Bool = false) async {
    guard canPublish else { return }
    if requiresRetryConfirmation && !confirmedRetry {
      needsRetryConfirmation = true
      return
    }
    operation = .publishing
    publicationError = nil
    requiresRetryConfirmation = false
    needsRetryConfirmation = false
    let post = submission
    defer { operation = .idle }
    _ = await flushDraft()
    guard isCurrentSession(), !Task.isCancelled else { return }
    do {
      let descriptor = try await publish(post)
      guard isCurrentSession() else { return }
      published = descriptor
      await removePublishedDraft()
      guard isCurrentSession() else { return }
      await onPublished(descriptor, post, draftError)
    } catch { handlePublicationError(error) }
  }

  func dismissPublicationError() { publicationError = nil }

  public func discard() async -> Bool {
    guard isReady, operation == .idle, isCurrentSession(), let drafts else { return false }
    operation = .discarding
    defer { operation = .idle }
    hideSavedNotice()
    await cancelPendingSave()
    do {
      try await drafts.remove()
      guard isCurrentSession() else { return false }
      editor.loadSource("")
      isPrivate = false
      observedPost = submission
      observedCursor = draftCursor
      requiresRetryConfirmation = false
      needsRetryConfirmation = false
      draftSaved = false
      draftError = nil
      return true
    } catch {
      draftError = .composerDeleteError
      return false
    }
  }

  public func perform(_ action: @escaping @MainActor () async -> Void) {
    guard actionTask == nil else { return }
    actionTask = Task { [weak self] in
      await action()
      self?.actionTask = nil
    }
  }

  public func stop() {
    hideSavedNotice()
    saveTask?.cancel()
    actionTask?.cancel()
    restoreTask?.cancel()
  }
}

extension CommunityComposerViewModel: HashableObject {}

private extension CommunityComposerViewModel {
  private func restoreDraft(_ drafts: CommunityDrafts) async {
    do {
      let snapshot = try await drafts.load()
      guard isCurrentSession(), !Task.isCancelled else { return }
      if let snapshot {
        isPrivate = replyTarget == nil && snapshot.isPrivate
        editor.loadRichText(.init(markdown: snapshot.content, entities: snapshot.entities))
        editor.restoreCursor(snapshot.cursor)
        draftSaved = true
      }
    } catch {
      guard isCurrentSession(), !Task.isCancelled else { return }
      draftError = .composerRestoreError
    }
    observedPost = submission
    observedCursor = draftCursor
    isReady = true
  }

  private var submission: CommunityPostSubmission {
    .init(rich: editor.richText, isPrivate: isPrivate)
  }

  private func publish(_ post: CommunityPostSubmission) async throws -> PostDescriptor {
    if let replyTarget {
      let continues: Bool
      do { continues = try await continuesThread() }
      catch CommunityError.unauthorized { throw CommunityError.unauthorized }
      catch { throw ReplyPreparationError.detailsUnavailable }
      guard isCurrentSession(), !Task.isCancelled else { throw CancellationError() }
      let target = CommunityReplyTarget(post: replyTarget, continueThread: continues)
      return try await service.reply(parent: target, rich: post.rich)
    }
    return try await service.publish(post: post)
  }

  private func handlePublicationError(_ error: Error) {
    guard isCurrentSession() else { return }
    switch error {
    case ReplyPreparationError.detailsUnavailable: publicationError = .postRepliesLoadError
    case CommunityError.unauthorized:
      publicationError = .sessionExpired
      onUnauthorized()
    case let CommunityError.rejected(status): publicationError = .composerRejected(status)
    default:
      requiresRetryConfirmation = true
      publicationError = .composerUncertain
    }
  }

  private var draftCursor: Int? { editor.sourceOnly ? nil : editor.selection.location }

  private func observingDrafts(_ original: CommunityDrafts) -> CommunityDrafts {
    var drafts = original
    drafts.load = { [weak self] in
      guard let snapshot = try await original.load(), self?.suppressDraft(snapshot.content) != true else { return nil }
      return snapshot
    }
    drafts.save = { [weak self] snapshot in
      try await original.save(snapshot)
      self?.didSaveDraft(snapshot.content)
    }
    return drafts
  }

  private func scheduleSave(_ post: CommunityPostSubmission, cursor: Int?, showsNotice: Bool) {
    let previous = saveTask
    let clock = clock
    previous?.cancel()
    saveTask = Task { [weak self] in
      await previous?.value
      do { try await clock.sleep(for: Constants.autosaveDelay) } catch { return }
      guard !Task.isCancelled else { return }
      await self?.save(post, cursor: cursor)
      guard !Task.isCancelled else { return }
      if showsNotice { self?.showSavedNotice(for: post.rich.markdown) }
    }
  }

  private func saveCurrentDraft() async {
    guard isReady, published == nil, isCurrentSession() else { return }
    do { try await editor.prepareForSaving() } catch {
      draftError = .composerSaveError
      return
    }
    await save(submission, cursor: draftCursor)
  }

  private func cancelPendingSave() async {
    // Cancellation stops debounce; an in-flight write must finish before deletion.
    let previous = saveTask
    previous?.cancel()
    await previous?.value
    saveTask = nil
  }

  private func removePublishedDraft() async {
    guard let drafts else { return }
    await cancelPendingSave()
    do {
      try await drafts.remove()
      draftError = nil
    } catch {
      draftError = .composerCleanupError
    }
  }

  private func hideSavedNotice() {
    noticeTask?.cancel()
    noticeTask = nil
    showsSavedNotice = false
  }

  private func showSavedNotice(for text: String) {
    guard draftSaved, draftError == nil, editor.markdown == text,
      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      isCurrentSession(), !isPublishing, published == nil else { return }
    showsSavedNotice = true
    let clock = clock
    noticeTask = Task { [weak self] in
      do { try await clock.sleep(for: Constants.noticeDuration) } catch { return }
      self?.showsSavedNotice = false
    }
  }

  private func save(_ post: CommunityPostSubmission, cursor: Int?) async {
    guard let drafts, published == nil, isCurrentSession() else { return }
    do {
      try await drafts.save(.init(
        content: post.rich.markdown,
        cursor: cursor,
        entities: post.rich.entities,
        isPrivate: post.isPrivate
      ))
      guard isCurrentSession() else { return }
      draftError = nil
      draftSaved = submission == post
    } catch {
      guard isCurrentSession() else { return }
      draftError = .composerSaveError
    }
  }
}

private enum ReplyPreparationError: Error { case detailsUnavailable }

private enum ComposerOperation {
  case idle, publishing, discarding
}

private enum Constants {
  static let autosaveDelay: Duration = .seconds(1)
  static let noticeDuration: Duration = .seconds(2)
}
