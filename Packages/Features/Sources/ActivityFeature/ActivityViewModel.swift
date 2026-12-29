import ActivityService
import CommunityProfileService
import CommunityService
import Dependencies
import Foundation
import Models
import Observation
import PushRegistrationService

@MainActor @Observable
public final class ActivityViewModel {
  public private(set) var events: [ActivityEvent] = []
  public private(set) var isLoading = false
  public private(set) var isLoadingMore = false
  public private(set) var nextID: String?
  public private(set) var error: LocalizedStringResource?
  public private(set) var pageError: LocalizedStringResource?
  public var destination: Destination?
  private(set) var notificationAuthorization: PushAuthorizationStatus?
  private(set) var isUpdatingNotifications = false
  @ObservationIgnored @Dependency(ActivityService.self) private var service
  @ObservationIgnored @Dependency(CommunityProfileService.self) private var profile
  @ObservationIgnored @Dependency(PushRegistrationService.self) private var pushRegistration
  @ObservationIgnored @Dependency(\.date.now) private var now
  private var session: CommunitySession?
  private var generation = 0
  private var hasLoaded = false
  private(set) var isMarkingAllRead = false
  private(set) var markAllFailed = false
  private var readThroughID: Int64?
  private var readIDs: Set<Int64> = []
  private let onUnauthorized: () -> Void

  public init(onUnauthorized: @escaping () -> Void) {
    self.onUnauthorized = onUnauthorized
  }

  public func start() async {
    guard let current = profile.currentSession() else { onUnauthorized(); return }
    if session != current { reset(for: current) }
    if !hasLoaded { await load() }
    else if let session { await acknowledgeUnreads(session) }
  }

  public func load() async {
    guard let session, profile.isCurrentSession(session), !isLoading else { return }
    generation += 1
    let request = generation
    isLoading = true
    isLoadingMore = false
    error = nil
    pageError = nil
    defer { if generation == request { isLoading = false } }
    do {
      let page = try await service.list(nil, session)
      guard accepts(session, generation: request) else { return }
      events = merged(page.events)
      nextID = page.nextID
      hasLoaded = true
      isLoading = false
      await acknowledgeUnreads(session)
    } catch {
      guard generation == request else { return }
      handle(error, session: session) { self.error = .activityLoadError }
    }
  }

  public func loadMore() async {
    guard let session, profile.isCurrentSession(session), let cursor = nextID,
          !isLoading, !isLoadingMore else { return }
    let request = generation
    isLoadingMore = true
    pageError = nil
    defer { if generation == request { isLoadingMore = false } }
    do {
      let page = try await service.list(cursor, session)
      guard accepts(session, generation: request) else { return }
      events = merged(events + page.events)
      nextID = page.nextID == cursor ? nil : page.nextID
    } catch {
      guard generation == request else { return }
      handle(error, session: session) { self.pageError = .activityLoadError }
    }
  }

  public func openButtonTapped(_ event: ActivityEvent) {
    guard let session, profile.isCurrentSession(session), destination?.discussion == nil else { return }
    switch event.content {
    case .reply, .mention, .indirectReplies:
      destination = .discussion(.init(event: event, session: session))
    case let .friendRequest(from), let .friendRequestAccepted(from):
      guard let accessHash = try? UserAccessHash(from.accessHash) else { return }
      destination = .profile(.init(event: event, session: session, userID: UserId(from.id), accessHash: accessHash))
    }
  }

  public func profileOpened(_ destination: Destination.Profile) async {
    guard !destination.event.isRead, profile.isCurrentSession(destination.session) else { return }
    do {
      try await service.markRead(destination.event.id, destination.session)
      didRead(destination.event.id, session: destination.session)
    } catch {
      handle(error, session: destination.session) {}
    }
  }

  func markAllRead() async {
    guard let session, profile.isCurrentSession(session), !isMarkingAllRead else { return }
    let newest = events.map(\.id).max()
    let requestGeneration = generation
    isMarkingAllRead = true
    markAllFailed = false
    defer { if self.session == session { isMarkingAllRead = false } }
    do {
      try await service.markAllRead(session: session)
      guard self.session == session, profile.isCurrentSession(session) else { return }
      if let newest { readThroughID = max(readThroughID ?? newest, newest) }
      events = merged(events)
      if isLoading || isLoadingMore || generation != requestGeneration || newest == nil {
        generation += 1
        isLoading = false
        isLoadingMore = false
        await load()
      }
    } catch {
      handle(error, session: session) { markAllFailed = true }
    }
  }

  public func didRead(_ id: Int64, session: CommunitySession) {
    guard self.session == session, profile.isCurrentSession(session) else { return }
    readIDs.insert(id)
    if let index = events.firstIndex(where: { $0.id == id }) { events[index].isRead = true }
  }

  public func avatarURL(for event: ActivityEvent) -> URL? {
    event.owner?.avatar.map(profile.avatarURL)
  }

  func events(in group: ActivityTimeGroup) -> [ActivityEvent] {
    events.filter { timeGroup(for: $0.date) == group }
  }

  var showsNotificationBanner: Bool {
    guard let notificationAuthorization else { return false }
    return notificationAuthorization != .authorized
  }

  var notificationBannerTitle: LocalizedStringResource {
    notificationAuthorization == .denied
      ? .activityNotificationsDisabledTitle
      : .activityNotificationsEnableTitle
  }

  var notificationBannerMessage: LocalizedStringResource {
    notificationAuthorization == .denied
      ? .activityNotificationsDisabledMessage
      : .activityNotificationsEnableMessage
  }

  func refreshNotificationAuthorization() async {
    let status = await pushRegistration.authorizationStatus()
    guard !Task.isCancelled else { return }
    notificationAuthorization = status
    if status == .authorized { pushRegistration.refresh() }
  }

  func notificationBannerTapped() async {
    guard !isUpdatingNotifications else { return }
    isUpdatingNotifications = true
    defer { isUpdatingNotifications = false }
    let status = await pushRegistration.authorizationStatus()
    guard !Task.isCancelled else { return }
    switch status {
    case .notDetermined: await pushRegistration.requestAuthorizationIfNeeded()
    case .denied: await pushRegistration.openNotificationSettings()
    case .authorized: break
    }
    await refreshNotificationAuthorization()
  }
}

private extension ActivityViewModel {
  private func acknowledgeUnreads(_ session: CommunitySession) async {
    guard profile.isCurrentSession(session), !Task.isCancelled else { return }
    do {
      try await service.acknowledgeUnreads(session)
    } catch {
      handle(error, session: session) {}
    }
  }

  private func merged(_ source: [ActivityEvent]) -> [ActivityEvent] {
    var seen: Set<Int64> = []
    return source.compactMap { event in
      guard seen.insert(event.id).inserted else { return nil }
      var event = event
      if readIDs.contains(event.id) || readThroughID.map({ event.id <= $0 }) == true {
        event.isRead = true
      }
      return event
    }.sorted { $0.date == $1.date ? $0.id > $1.id : $0.date > $1.date }
  }

  private func accepts(_ session: CommunitySession, generation: Int) -> Bool {
    self.generation == generation && profile.isCurrentSession(session) && !Task.isCancelled
  }

  private func handle(_ error: any Error, session: CommunitySession, fallback: () -> Void) {
    guard profile.isCurrentSession(session), !Task.isCancelled, !(error is CancellationError) else { return }
    if error as? CommunityError == .unauthorized {
      profile.clearSession()
      onUnauthorized()
    } else { fallback() }
  }

  private func reset(for session: CommunitySession) {
    self.session = session
    events = []
    readIDs = []
    readThroughID = nil
    markAllFailed = false
    isMarkingAllRead = false
    nextID = nil
    destination = nil
    hasLoaded = false
    generation += 1
    isLoading = false
    isLoadingMore = false
    error = nil
    pageError = nil
  }

  private func timeGroup(for date: Date) -> ActivityTimeGroup {
    let calendar = Calendar.current
    if calendar.isDate(date, inSameDayAs: now) { return .today }
    if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
       calendar.isDate(date, inSameDayAs: yesterday) { return .yesterday }
    return .older
  }
}

enum ActivityTimeGroup: CaseIterable, Identifiable {
  case today, yesterday, older
  var id: Self { self }
}
