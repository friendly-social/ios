import AudioPlayerFeature
import CommunityRootFeature
import FeedFeature
import FriendlyUIKit
import NotificationDetailsApi
import ProfileFeature
import SwiftUI

struct MainView<NotificationContent: View>: View {
  @State private var viewModel: MainViewModel
  @State private var tabsHidingBar: Set<MainViewModel.Tab> = []
  @Binding private var route: AppViewModel.MainRoute?
  @Binding private var destination: AppViewModel.Destination?
  private let onOpenNotification: (NotificationSelection) -> Void
  private let notificationContent: (AppViewModel.Destination) -> NotificationContent

  init(
    routeToSignUp: @escaping () -> Void,
    route: Binding<AppViewModel.MainRoute?>,
    destination: Binding<AppViewModel.Destination?>,
    onOpenNotification: @escaping (NotificationSelection) -> Void,
    @ViewBuilder notificationContent: @escaping (AppViewModel.Destination) -> NotificationContent
  ) {
    let mainModel = MainViewModel(routeToSignUp: routeToSignUp)
    viewModel = mainModel
    _route = route
    _destination = destination
    self.onOpenNotification = onOpenNotification
    self.notificationContent = notificationContent
  }

  var body: some View {
    TabView(selection: $viewModel.selectedItem) {
      Tab(.communityTab, systemImage: Constants.community, value: .community) {
        tabNavigation(for: .community) { communityView() }
      }
      Tab(.mainFeed, systemImage: Constants.feed, value: .feed) {
        tabNavigation(for: .feed) { FeedView() }
      }
      Tab(.mainProfile, systemImage: Constants.profile, value: .profile) {
        tabNavigation(for: .profile) { profileView() }
      }
    }
    .markdownAudioAccessory(tabBarHidden: tabsHidingBar.contains(viewModel.selectedItem))
    .communityEditorSheet(viewModel.communityModel)
    .animation(.default, value: tabsHidingBar.contains(viewModel.selectedItem))
    .onChange(of: route, initial: true) {
      guard let route else { return }
      viewModel.open(route, onOpenNotification: onOpenNotification)
      self.route = nil
    }
  }
}

private extension MainView {
  private func communityView() -> some View {
    CommunityRootView(model: viewModel.communityModel)
      .navigationDestination(item: $destination) { destination in
        notificationContent(destination)
      }
  }

  private func profileView() -> some View {
    ProfileView(mode: .selfProfile(.init(routeToSignUp: viewModel.routeToSignUp)))
  }

  private func tabNavigation<Content: View>(
    for tab: MainViewModel.Tab,
    @ViewBuilder content: () -> Content
  ) -> some View {
    NavigationStack(root: content)
      .toolbarVisibility(tabsHidingBar.contains(tab) ? .hidden : .automatic, for: .tabBar)
      .onTabBarHiddenChange { hidden in
        if hidden {
          tabsHidingBar.insert(tab)
        } else {
          tabsHidingBar.remove(tab)
        }
      }
  }
}

private enum Constants {
  static let community = "text.bubble"
  static let feed = "newspaper"
  static let profile = "person.crop.circle"
}
