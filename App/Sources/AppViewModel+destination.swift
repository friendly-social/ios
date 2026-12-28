import CommunityProfileService
import Foundation
import NotificationDetailsApi
import NotificationOpeningService
import Observation

extension AppViewModel {
  enum Destination: Hashable, Identifiable {
    case notification(Notification)

    var id: UUID {
      switch self {
      case let .notification(notification): notification.id
      }
    }
  }

  @Observable
  final class Notification: Hashable {
    enum State {
      case pending
      case loading
      case opened(OpenedNotification)
      case failed
    }

    let id = UUID()
    let selection: NotificationSelection
    var session: CommunitySession?
    var state = State.pending

    init(selection: NotificationSelection) {
      self.selection = selection
    }

    static func == (lhs: Notification, rhs: Notification) -> Bool { lhs === rhs }

    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
  }

  enum Screen: Hashable {
    case empty
    case signUp
    case main
    case qrAddFriend
  }

  enum MainRoute: Hashable {
    case feed
    case community
    case notification(NotificationSelection)
  }

  func showNotification(_ selection: NotificationSelection) {
    destination = .notification(.init(selection: selection))
  }

  func openNotification(_ selection: NotificationSelection?) {
    guard let selection, selection.id > 0 else { return }
    mainRoute = .notification(selection)
  }
}
