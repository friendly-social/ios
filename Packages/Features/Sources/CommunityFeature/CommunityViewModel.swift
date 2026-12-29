import ActivityService
import CommunityDraftService
import CommunityPostListFeature
import CommunityProfileService
import CommunityService
import Dependencies
import Foundation
import Models
import Observation

@MainActor @Observable
public final class CommunityViewModel {
  enum DraftState { case unknown, empty, available }
  private(set) var draftState: DraftState = .unknown
  @ObservationIgnored @Dependency(CommunityDraftService.self) private var draftService
  private var readState: PostReadState?
  private let pagination: PostPagination
  private let showsOwnPosts: Bool
  private(set) var feedPosts: [CommunityFeedPost] = []

  public var posts: [CommunityPost] { feedPosts.map { displayedPost($0.post) } }
  package var hasMoreThanOnePage: Bool { pagination.hasMoreThanOnePage }

  func displayedPost(_ post: CommunityPost) -> CommunityPost {
    readState?.applyingReads(to: post) ?? post
  }

  @ObservationIgnored @Dependency(CommunityFeedPreparationService.self) private var feedPreparation
  private(set) var hasNewActivity = false
  @ObservationIgnored @Dependency(ActivityService.self) private var activityService
  public var isLoading: Bool { pagination.isLoading }
  public var nextID: String? { pagination.nextID }
  public var error: LocalizedStringResource? {
    pagination.failedPage == nil ? nil : .feedLoadError
  }
  public var notice: LocalizedStringResource?
  var destination: Destination?
  public var composerTitle: LocalizedStringResource { destination?.composer?.title ?? .composerTitle }
  public private(set) var currentUser: CommunityPost.Owner?
  private var replyTarget: PostDescriptor?
  private var loadCurrentUser: (() async throws -> CommunityPost.Owner?)?
  public private(set) var deletingID: Int64?
  public var mutationError: LocalizedStringResource?
  package private(set) var accountID: Int64?
  @ObservationIgnored @Dependency(CommunityService.self) private var service
  @ObservationIgnored @Dependency(CommunityProfileService.self) private var profileService
  private var isCurrentSession: () -> Bool = { false }
  private var onUnauthorized: () -> Void
  private var refreshTask: Task<Void, Never>?
  private var deleteTask: Task<Void, Never>?
  private var loadMoreTask: Task<Void, Never>?
  private var pendingPosts: [CommunityPost] = []
  private var publishedDrafts: Set<String> = []

  public func avatarURL(_ avatar: CommunityPost.Owner.Avatar) -> URL {
    profileService.avatarURL(avatar)
  }

  public init(profile: ProfileSelection? = nil, onUnauthorized: @escaping () -> Void) {
    pagination = PostPagination(profile: profile)
    showsOwnPosts = profile == .current
    self.onUnauthorized = onUnauthorized
  }

  public func dismissNavigation() {
    guard sheetDestination == nil else { return }
    destination = nil
  }

  @discardableResult
  public func start() -> Bool {
    guard let session = profileService.currentSession() else { return false }
    let profile = profileService
    let isCurrent: @Sendable () -> Bool = { profile.isCurrentSession(session) }
    hasNewActivity = false
    readState = PostReadState(accountID: session.accountID, sessionID: session.sessionID)
    accountID = session.accountID
    currentUser = profile.cachedOwner(session)
    loadCurrentUser = { try await profile.loadOwner(session) }
    isCurrentSession = isCurrent
    let callback = onUnauthorized
    onUnauthorized = {
      profile.clearSession()
      callback()
    }
    return true
  }

  func openProfile(_ user: CommunityPost.Owner) {
    guard let accessHash = try? UserAccessHash(user.accessHash) else { return }
    destination = .author(id: UserId(user.id), accessHash: accessHash)
  }

  func openActivity() {
    destination = .activity
  }

  func openDetails(_ item: CommunityFeedPost, focusReply: Bool = false, video: URL? = nil) {
    guard navigationDestination == nil else { return }
    destination = .post(PostDetailRoute(
      descriptor: item.post.descriptor,
      model: makeDetails(for: item),
      focusReplyOnAppear: focusReply,
      video: video
    ))
  }

  func makeDetails(for item: CommunityFeedPost) -> CommunityPostDetailViewModel {
    withDependencies(from: self) {
      let details = CommunityPostDetailViewModel(
        post: item.post,
        selectedRow: item,
        currentOwner: currentUser,
        onUnauthorized: onUnauthorized,
        onRepostChange: { [weak self] descriptor, shared in
          self?.updateProfileRepost(item, descriptor: descriptor, shared: shared)
        },
        onMutation: { [weak self] updated in await self?.applyDetailMutation(updated) })
      return details
    }
  }

  private func updateProfileRepost(
    _ item: CommunityFeedPost,
    descriptor: PostDescriptor,
    shared: Bool
  ) {
    guard showsOwnPosts, isCurrentSession(), item.post.descriptor == descriptor else { return }
    invalidateLoad()
    feedPosts.removeAll { $0.post.descriptor == descriptor }
    if shared { feedPosts.insert(item, at: 0) }
  }

  private func applyDetailMutation(_ updated: CommunityPost) async {
    guard isCurrentSession() else { return }
    invalidateLoad()
    if case .deleted = updated {
      feedPosts.removeAll { $0.id == updated.id }
      pendingPosts.removeAll { $0.id == updated.id }
      return
    }
    guard feedPosts.contains(where: { $0.id == updated.id }) else { return }
    let prepared = await feedPreparation.prepare(updated)
    guard isCurrentSession() else { return }
    invalidateLoad()
    feedPosts = feedPosts.map { $0.id == updated.id ? prepared : $0 }
    pendingPosts = pendingPosts.map { $0.id == updated.id ? updated : $0 }
  }

  func refreshActivity() async {
    guard isCurrentSession(), !Task.isCancelled,
          let session = profileService.currentSession() else { return }
    do {
      let hasNew = try await activityService.hasNewUnreads(session)
      guard profileService.isCurrentSession(session), !Task.isCancelled else { return }
      hasNewActivity = hasNew
    } catch CommunityError.unauthorized {
      if profileService.isCurrentSession(session), !Task.isCancelled { onUnauthorized() }
    } catch { }
  }

  public func loadProfile() async {
    guard let loadCurrentUser, isCurrentSession(), !Task.isCancelled else { return }
    do {
      let user = try await loadCurrentUser()
      guard isCurrentSession(), !Task.isCancelled else { return }
      currentUser = user
    } catch CommunityError.unauthorized {
      guard isCurrentSession(), !Task.isCancelled else { return }
      onUnauthorized()
    } catch { /* Profile failure must not hide a usable feed. */  }
  }

  public func reply(to post: CommunityPost) {
    guard deletingID == nil, sheetDestination == nil, isCurrentSession() else { return }
    replyTarget = post.descriptor
    withDependencies(from: self) {
      let model = CommunityComposerViewModel(
        replyTo: post.descriptor, onUnauthorized: onUnauthorized,
        onPublished: { [weak self] in await self?.didPublish($0, submission: $1, warning: $2) }
      )
      if model.start() { destination = .compose(model) }
    }
  }

  public func compose() {
    guard deletingID == nil, sheetDestination == nil, isCurrentSession() else { return }
    replyTarget = nil
    withDependencies(from: self) {
      let model = CommunityComposerViewModel(
        suppressDraft: { [weak self] in self?.publishedDrafts.contains($0) == true },
        didSaveDraft: { [weak self] in self?.publishedDrafts.remove($0) },
        onUnauthorized: onUnauthorized,
        onPublished: { [weak self] in await self?.didPublish($0, submission: $1, warning: $2) }
      )
      if model.start() { destination = .compose(model) }
    }
  }

  public func canManage(_ post: CommunityPost) -> Bool {
    showsPostActions(for: post) && isCurrentSession()
  }

  func canTranslate(_ post: CommunityPost) -> Bool {
    post.canTranslate(by: accountID)
  }

  func showsPostActions(for post: CommunityPost) -> Bool {
    guard let accountID else { return false }
    switch post {
    case let .published(post): return post.owner.id == accountID
    case .awaitingDetails: return true
    case .deleted: return false
    }
  }

  func observeDraft() async {
    guard let session = profileService.currentSession() else { return }
    let profile = profileService
    do {
      let updates = try await draftService.postDraftUpdates(session.accountID, session.sessionID)
      for await source in updates {
        guard !Task.isCancelled, profile.isCurrentSession(session) else { return }
        draftState = source == nil || source.map(publishedDrafts.contains) == true ? .empty : .available
      }
    } catch { }
  }

  public func editButtonTapped(_ post: CommunityPost) {
    guard canManage(post), deletingID == nil, sheetDestination == nil else { return }
    withDependencies(from: self) {
      let model = CommunityEditViewModel(
        post: post,
        onUnauthorized: onUnauthorized,
        onSaved: { [weak self] updated in await self?.applyEditedPost(updated) })
      model.start()
      destination = .edit(model)
    }
  }

  private func applyEditedPost(_ updated: CommunityPost) async {
    await applyDetailMutation(updated)
    guard isCurrentSession() else { return }
    notice = nil
  }

  public func deleteConfirmed(_ post: CommunityPost) async {
    guard canManage(post), deletingID == nil, sheetDestination == nil, !Task.isCancelled
    else { return }
    deletingID = post.id
    mutationError = nil
    defer { deletingID = nil }
    do {
      try await service.delete(post.id)
      guard isCurrentSession() else { return }
      invalidateLoad()
      feedPosts.removeAll { $0.id == post.id }
      pendingPosts.removeAll { $0.id == post.id }
      notice = nil
    } catch CommunityError.unauthorized {
      guard isCurrentSession() else { return }
      onUnauthorized()
    } catch CommunityError.rejected(let status) {
      guard isCurrentSession() else { return }
      mutationError =
        status == 404
        ? .postDeleteUnavailable
        : .postDeleteRejected(status)
    } catch {
      guard isCurrentSession() else { return }
      mutationError = .postDeleteUncertain
    }
  }

  public func deleteButtonTapped(_ post: CommunityPost) {
    guard deleteTask == nil else { return }
    deleteTask = Task {
      await deleteConfirmed(post)
      deleteTask = nil
    }
  }

  func retryPage() async {
    await load(more: pagination.failedPage == .next)
  }

  public func loadMoreButtonTapped() {
    guard loadMoreTask == nil else { return }
    loadMoreTask = Task {
      await load(more: true)
      loadMoreTask = nil
    }
  }

  public func load(more: Bool = false) async {
    guard isCurrentSession(), !Task.isCancelled else { return }
    let started = ContinuousClock.Instant.now
    let previous = feedPosts
    let preparation = feedPreparation
    do {
      let result = try await pagination.load(
        more ? .next : .first,
        current: more ? previous.map(\.post) : [],
        pending: pendingPosts
      ) { posts in
        try await preparation.prepare(posts, reusing: previous)
      }
      guard let result, isCurrentSession(), !Task.isCancelled else { return }
      pendingPosts = result.pending
      feedPosts = result.rows
      if !more { readState?.refreshed(since: started) }
    } catch CommunityError.unauthorized {
      if isCurrentSession(), !Task.isCancelled { onUnauthorized() }
    } catch {
      // The failed page is retained by pagination for the retry action.
      return
    }
  }

  func didPublish(
    _ descriptor: PostDescriptor,
    submission: CommunityPostSubmission,
    warning: LocalizedStringResource?
  ) async {
    guard isCurrentSession() else { return }
    if replyTarget != nil {
      replyTarget = nil
      if destination?.composer != nil { destination = nil }
      notice = warning
      refreshTask?.cancel()
      refreshTask = Task { [weak self] in await self?.load() }
      return
    }
    let post = CommunityPost.awaitingDetails(.init(
      descriptor: descriptor,
      rich: submission.rich,
      isPrivate: submission.isPrivate,
      owner: currentUser,
      date: .now
    ))
    let prepared = await feedPreparation.prepare(post)
    guard isCurrentSession() else { return }
    invalidateLoad()
    if warning != nil { publishedDrafts.insert(submission.rich.markdown) }
    draftState = .empty
    pendingPosts.insert(post, at: 0)
    feedPosts.removeAll { $0.id == post.id }
    feedPosts.insert(prepared, at: 0)
    notice = warning
    if destination?.composer != nil { destination = nil }
    refreshTask?.cancel()
    refreshTask = Task { [weak self] in await self?.load() }
  }

  public func stop() {
    refreshTask?.cancel()
    deleteTask?.cancel()
    loadMoreTask?.cancel()
    destination?.composer?.stop()
    pagination.invalidate()
  }
}

extension CommunityViewModel {
  enum Destination {
    case post(PostDetailRoute)
    case activity
    case author(id: UserId, accessHash: UserAccessHash)
    case compose(CommunityComposerViewModel)
    case edit(CommunityEditViewModel)
  }

  struct PostDetailRoute: Hashable {
    let model: CommunityPostDetailViewModel
    let video: URL?
    let focusReplyOnAppear: Bool
    private let descriptor: PostDescriptor

    init(
      descriptor: PostDescriptor,
      model: CommunityPostDetailViewModel,
      focusReplyOnAppear: Bool,
      video: URL?
    ) {
      self.video = video
      self.model = model
      self.descriptor = descriptor
      self.focusReplyOnAppear = focusReplyOnAppear
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
      lhs.descriptor == rhs.descriptor
    }

    func hash(into hasher: inout Hasher) {
      hasher.combine(descriptor)
    }
  }
}

extension CommunityViewModel {
  var navigationDestination: Destination? {
    get {
      switch destination {
      case .post, .activity, .author: destination
      default: nil
      }
    }
    set {
      if let newValue { destination = newValue }
      else if navigationDestination != nil { destination = nil }
    }
  }

  var sheetDestination: Destination? {
    get {
      switch destination {
      case .compose, .edit: destination
      default: nil
      }
    }
    set {
      if let newValue { destination = newValue }
      else if sheetDestination != nil { destination = nil }
    }
  }
}

extension CommunityViewModel.Destination: Hashable, Identifiable {
  var id: Self { self }
}

extension CommunityViewModel.Destination {
  var composer: CommunityComposerViewModel? {
    guard case let .compose(model) = self else { return nil }
    return model
  }

  var editor: CommunityEditViewModel? {
    guard case let .edit(model) = self else { return nil }
    return model
  }
}

private extension CommunityViewModel {
  private func invalidateLoad() {
    refreshTask?.cancel()
    pagination.invalidate()
  }
}
