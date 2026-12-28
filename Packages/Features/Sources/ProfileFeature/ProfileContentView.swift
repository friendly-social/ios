import CommunityFeature
import CommunityMarkdownFeature
import Flow
import FriendlyUIKit
import Models
import ProfileService
import SwiftUI

struct ProfileContentView: View {
  let model: ProfileViewModel
  let profile: LoadedProfile
  @Environment(\.openURL) private var openURL

  @ScaledMetric(relativeTo: .subheadline) private var namesHeight = Constants.namesHeight

  var body: some View {
    if model.showsPosts, let posts = model.posts {
      CommunityView(
        model: posts,
        author: ProfileView.init(authorID:accessHash:),
        profileHeader: profileHeader
      )
    } else {
      ScrollView { profileHeader() }
    }
  }
}

private extension ProfileContentView {
  private func profileHeader() -> some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: Constants.spacing) {
        headerView()
        if model.canBindEmail { emailBindingButton() }
        if case let .other(friendship, _) = profile.relationship { friendshipView(friendship) }
      }
      .padding(Constants.spacing)
      section { aboutView() }
      if model.enableSignOut {
        section { ownFriendsView() }
      } else if let preview = model.commonFriendsPreview {
        section { friendsView(preview, isOwn: false) }
      }
    }
  }

  private func section<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Divider()
      VStack(alignment: .leading, spacing: Constants.sectionSpacing, content: content)
        .padding(Constants.spacing)
    }
  }

  private func headerView() -> some View {
    HStack(spacing: Constants.spacing) {
      AvatarView(
        url: profile.info.avatarUrl,
        size: Constants.avatarSize,
        openLabel: .profileOpenAvatar,
        isPresented: model.photoDestination != nil
      ) { image, sourceFrame in
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
          model.showAvatar(
            image,
            sourceFrame: sourceFrame
          )
        }
      }
      VStack(alignment: .leading, spacing: Constants.smallSpacing) {
        Text(verbatim: profile.info.nickname.displayName(isFrozen: profile.info.isFrozen))
          .font(.title2.bold())
        socialLinkView()
      }
      Spacer(minLength: Constants.minimumSpacing)
    }
  }

  private func emailBindingButton() -> some View {
    ActionCard(
      title: .profileEditBindEmailButton,
      message: .profileBindEmailHint,
      systemImage: Constants.emailSymbol,
      backgroundColor: Color(.emailCardBackground),
      foregroundColor: .accentColor,
      action: model.showEmailBinding
    )
  }

  @ViewBuilder
  private func socialLinkView() -> some View {
    if let url = model.socialLinkDestination {
      Button { openURL(url) } label: {
        HStack(spacing: Constants.smallSpacing) {
          Text(url.absoluteString).lineLimit(Constants.socialLinkLineLimit)
          Image(systemName: Constants.linkSymbol)
        }
        .font(.subheadline)
      }
    }
  }

  @ViewBuilder
  private func friendshipView(_ friendship: Friendship) -> some View {
    switch friendship {
    case .friends: EmptyView()
    case .incomingRequest: friendshipButton(.profileAcceptFriend)
    case .outgoingRequest: friendshipButton(.profileRequestSent).disabled(true)
    case .outgoingDecline, .none: friendshipButton(.profileAddFriend)
    }
  }

  private func friendshipButton(_ title: LocalizedStringResource) -> some View {
    Button { Task { await model.requestFriend() } } label: {
      Text(title).frame(maxWidth: .infinity)
    }
    .buttonStyle(.borderedProminent)
    .disabled(model.isUpdatingFriendship)
  }

  @ViewBuilder
  private func aboutView() -> some View {
    sectionTitle(.profileAbout)
    VStack(alignment: .leading, spacing: Constants.smallSpacing) {
      if let document = model.descriptionDocument {
        MarkdownPreview(document: document).font(.subheadline).foregroundStyle(.primary)
      } else {
        Text(profile.info.description.string).foregroundStyle(.primary)
      }
      HFlow(horizontalAlignment: .leading, verticalAlignment: .top) {
        ForEach(profile.info.interests, id: \.string) { interest in
          ChipView(text: interest.string)
        }
      }
    }
  }

  @ViewBuilder
  private func ownFriendsView() -> some View {
    switch model.friendsState {
    case .loading: ProgressView().frame(maxWidth: .infinity)
    case .failed:
      sectionTitle(.profileFriends)
      friendsRefreshError()
    case let .loaded(friends):
      if friends.isEmpty {
        sectionTitle(.profileFriends)
        Text(.profileFriendsEmpty).foregroundStyle(.secondary)
      } else if let preview = model.commonFriendsPreview {
        friendsView(preview, isOwn: true)
      }
      if model.friendsRefreshFailed { friendsRefreshError() }
    }
  }

  private func friendsRefreshError() -> some View {
    VStack(alignment: .leading, spacing: Constants.smallSpacing) {
      Text(.profileFriendsLoadError).foregroundStyle(.secondary)
      Button(.profileFriendsRetry) { Task { await model.loadFriends() } }
    }
  }

  private func sectionTitle(_ title: LocalizedStringResource) -> some View {
    Text(title).font(.headline).accessibilityAddTraits(.isHeader)
  }

  @ViewBuilder
  private func friendsView(_ preview: FriendsPreview, isOwn: Bool) -> some View {
    HStack {
      sectionTitle(isOwn ? .profileFriends : .profileCommonFriends)
      Spacer()
      Button(.profileSeeAll, action: model.showProfileFriends)
        .foregroundStyle(Color.accentColor)
    }
    Button(action: model.showProfileFriends) {
      HStack(spacing: Constants.smallSpacing) {
        FriendsAvatarsView(preview: preview, style: .profile)
        friendsNames(preview)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }

  private func friendsNames(_ preview: FriendsPreview) -> some View {
    ViewThatFits(in: .vertical) {
      ForEach(preview.visibleNames.indices.reversed(), id: \.self) { index in
        let names = preview.visibleNames.prefix(index + 1).joined(separator: ", ")
        let hasOthers = preview.hasOthers || index < preview.visibleNames.count - 1
        let label = hasOthers ? Text(.profileFriendsAndOthers(names)) : Text(verbatim: names)
        label.fixedSize(horizontal: false, vertical: index > 0)
      }
    }
    .font(.subheadline)
    .foregroundStyle(.primary)
    .frame(maxHeight: namesHeight, alignment: .leading)
    .truncationMode(.middle)
  }
}

private enum Constants {
  static let avatarSize: CGFloat = 76
  static let spacing: CGFloat = 16
  static let smallSpacing: CGFloat = 8
  static let linkSymbol = "arrow.up.right"
  static let emailSymbol = "envelope"
  static let sectionSpacing: CGFloat = 12
  static let minimumSpacing: CGFloat = 0
  static let socialLinkLineLimit = 1
  static let namesHeight: CGFloat = 40
}
