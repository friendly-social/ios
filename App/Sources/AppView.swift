import AudioPlayerFeature
import CommunityFeature
import FriendlyUIKit
import ProfileFeature
import ScannerFeature
import SignUpFeature
import SwiftUI
import UIKit

struct AppView: View {
  @State private var viewModel: AppViewModel = AppViewModel()
  private let notificationResponses: NotificationResponseStore

  init(notificationResponses: NotificationResponseStore) {
    self.notificationResponses = notificationResponses
  }

  var body: some View {
    destinationView
      .environment(\.profileSessionRouter, viewModel)
      .animation(.easeInOut(duration: 0.3), value: viewModel.screen)
      .transition(.opacity)
      .onAppear {
        viewModel.appear()
      }
      .onOpenURL { url in
        viewModel.open(url)
      }
      .onChange(of: notificationResponses.selection, initial: true) {
        viewModel.openNotification(notificationResponses.consume())
      }
      .alert(item: $viewModel.friendLinkAlert) { alert in
        friendLinkAlert(alert)
      }
  }
}

private extension AppView {
  private var destinationView: some View {
    ZStack {
      destinationContent()
      if viewModel.isProcessingFriendAccess {
        friendAccessOverlay()
      }
    }
  }

  private func friendAccessOverlay() -> some View {
    ProgressView()
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color(uiColor: .systemBackground), ignoresSafeAreaEdges: .all)
  }

  @ViewBuilder
  private func destinationContent() -> some View {
    switch viewModel.screen {
    case .empty:
      EmptyView()
    case .signUp:
      SignUpView(
        onSignUp: viewModel.onSignUp,
        onEmailLogin: viewModel.onEmailLogin,
        service: viewModel.profileFormService,
      )
    case .main:
      mainView().markdownAudioPlayback()
    case .qrAddFriend:
      ScanToUseAppView(
        onEmailLogin: viewModel.onEmailLogin,
        onSignOut: viewModel.signOut,
        onSuccess: viewModel.onAddFriendWithQr,
      )
    }
  }

  private func mainView() -> some View {
    MainView(
      routeToSignUp: viewModel.routeToSignUp,
      route: $viewModel.mainRoute,
      destination: $viewModel.destination,
      onOpenNotification: viewModel.showNotification
    ) { destination in
      switch destination {
      case let .notification(notification):
        NotificationDestinationView(
          notification: notification,
          load: { viewModel.startNotificationLoading(id: notification.id) },
          onUnauthorized: viewModel.routeToSignUp
        )
        .id(notification.id)
        .hidesTabBar()
      }
    }
  }

  private func friendLinkAlert(_ alert: AppViewModel.FriendLinkAlert) -> Alert {
    switch alert {
    case .authenticationRequired, .alreadyProcessing, .invalidInvite:
      Alert(
        title: Text(alert.title),
        message: Text(alert.message),
        dismissButton: .default(Text(.buttonBaseClose))
      )
    case .retryInvite:
      retryInviteAlert(alert)
    case .retryReconciliation:
      retryReconciliationAlert(alert)
    }
  }

  private func retryInviteAlert(_ alert: AppViewModel.FriendLinkAlert) -> Alert {
    Alert(
      title: Text(alert.title),
      message: Text(alert.message),
      primaryButton: .default(Text(.friendLinkRetryButton)) {
        viewModel.retryFriendLink()
      },
      secondaryButton: .cancel(Text(.friendLinkCancelButton)) {
        viewModel.cancelFriendLink()
      }
    )
  }

  private func retryReconciliationAlert(_ alert: AppViewModel.FriendLinkAlert) -> Alert {
    Alert(
      title: Text(alert.title),
      message: Text(alert.message),
      primaryButton: .default(Text(.friendLinkRetryButton)) {
        viewModel.retryFriendAccessReconciliation()
      },
      secondaryButton: .cancel(Text(.friendLinkCancelButton))
    )
  }
}

private struct NotificationDestinationView: View {
  let notification: AppViewModel.Notification
  let load: () -> Void
  let onUnauthorized: () -> Void

  var body: some View {
    contentView()
      .onAppear {
        if case .pending = notification.state { load() }
      }
  }
}

private extension NotificationDestinationView {
  @ViewBuilder
  private func contentView() -> some View {
    switch notification.state {
    case let .opened(content):
      switch content {
      case let .profile(id, accessHash):
        ProfileView(mode: .otherProfile(.init(id: id, accessHash: accessHash)))
      case let .discussion(discussion):
        CommunityDiscussionView(
          details: discussion.details,
          highlightedReplyID: discussion.replyID,
          onUnauthorized: onUnauthorized,
          author: ProfileView.init(authorID:accessHash:)
        )
      }
    case .failed:
      notificationError()
    case .pending, .loading:
      ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func notificationError() -> some View {
    ContentUnavailableView {
      Label(.notificationOpenTitle, systemImage: Constants.error)
    } description: {
      Text(.notificationOpenError)
    } actions: {
      Button(.notificationOpenRetry, action: load)
    }
  }
}

private enum Constants {
  static let error = "wifi.exclamationmark"
}
