import CommunityService
import Foundation
import SwiftUI

struct CommunityPostCard: View {
  let post: CommunityPost
  let content: CommunityFeedPost.Content
  let viewerID: Int64?
  let avatarURL: (CommunityPost.Owner.Avatar) -> URL
  let openProfile: ((CommunityPost.Owner) -> Void)?
  let canManage: Bool
  let canTranslate: Bool
  let isDeleting: Bool
  let actionsDisabled: Bool
  let edit: () -> Void
  let delete: () -> Void
  let reply: () -> Void
  let openDetails: (URL?) -> Void

  var body: some View {
    contentView()
  }
}

private extension CommunityPostCard {
  @ViewBuilder
  private func contentView() -> some View {
    VStack(alignment: .leading, spacing: 0) {
      CommunitySharedByView(
        post: post,
        viewerID: viewerID,
        avatarURL: avatarURL,
        openProfile: openProfile
      )
      authorAndContent()
    }
    .padding(.horizontal, Constants.horizontalPadding)
    .padding(.top, Constants.topPadding)
    .padding(.bottom, Constants.bottomPadding)
    .contentShape(.rect)
    // Keep the card's links, author and menu independently interactive.
    .onTapGesture { openDetails(nil) }
    .accessibilityAction(named: .postReadAll) { openDetails(nil) }
  }

  private func authorAndContent() -> some View {
    HStack(alignment: .top, spacing: Constants.columnSpacing) {
      avatarButton()
        .buttonStyle(.plain)
        .disabled(post.owner == nil || openProfile == nil)
        .accessibilityLabel(
          authorAccessibilityLabel())
      postColumnView()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func authorAccessibilityLabel() -> Text {
    if let owner = post.owner { return Text(.postProfile(owner.nickname)) }
    return Text(.postAuthor)
  }

  @ViewBuilder
  private func avatarButton() -> some View {
    Button {
      if let owner = post.owner { openProfile?(owner) }
    } label: {
      CommunityAvatar(owner: post.owner, avatarURL: avatarURL)
        .frame(width: Constants.avatarSize, height: Constants.avatarSize)
    }
  }

  private func postHeaderView() -> some View {
    CommunityPostHeader(
      post: post, openProfile: openProfile,
      canManage: canManage, isDeleting: isDeleting, actionsDisabled: actionsDisabled,
      edit: edit, delete: delete)
  }

  @ViewBuilder
  private func postColumnView() -> some View {
    CommunityPostTranslationView(original: content, allowsTranslation: canTranslate) { displayed, translation in
      VStack(alignment: .leading, spacing: Constants.headerSpacing) {
        postHeaderView()
        CommunityPostContent(
          content: displayed,
          expandsInPlace: false,
          viewerID: viewerID,
          openMention: openProfile,
          openDetails: openDetails
        )
        .textSelection(.disabled)
        postFooterView(translation)
      }
    }
  }

  private func postFooterView(_ translation: CommunityPostTranslationViewModel?) -> some View {
    HStack(spacing: Constants.footerSpacing) {
      if let translation, translation.languageLabel != nil {
        CommunityPostTranslationButton(model: translation)
      }
      CommunityPostFooter(
        post: post, avatarURL: avatarURL,
        reply: reply, openDetails: { openDetails(nil) })
    }
    .disabled(actionsDisabled)
  }
}

private enum Constants {
  static let columnSpacing: CGFloat = 10
  static let headerSpacing: CGFloat = 4
  static let footerSpacing: CGFloat = 8
  static let avatarSize: CGFloat = 40
  static let horizontalPadding: CGFloat = 16
  static let topPadding: CGFloat = 12
  static let bottomPadding: CGFloat = 8
}
