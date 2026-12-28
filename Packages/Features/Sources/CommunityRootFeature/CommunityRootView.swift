import ActivityRootFeature
import CommunityFeature
import ProfileFeature
import SwiftUI

@MainActor
public struct CommunityRootView: View {
  @Bindable private var model: CommunityRootViewModel

  public init(model: CommunityRootViewModel) {
    self.model = model
  }

  public var body: some View {
    contentView()
      .onAppear(perform: model.start)
  }
}

private extension CommunityRootView {
  @ViewBuilder
  private func contentView() -> some View {
    if let feed = model.feed {
      CommunityView(
        model: feed, author: ProfileView.init(authorID:accessHash:),
        activityDestination: {
        ActivityRootView(onUnauthorized: model.onSessionExpired)
      })
    } else {
      ContentUnavailableView(.communitySignInRequired, systemImage: Constants.signIn)
    }
  }
}

private enum Constants {
  static let signIn = "person.crop.circle.badge.exclamationmark"
}

public extension View {
  // Keep the feed sheet outside the tab bar's keyboard-driven layout updates.
  func communityEditorSheet(_ model: CommunityRootViewModel) -> some View {
    communityPostSheet(model.feed)
  }
}
