import CommunityService
import SwiftUI

extension CommunityPost {
  func canShare(viewerID: Int64?, isRoot: Bool) -> Bool {
    guard isRoot, let viewerID, case let .published(post) = self else { return false }
    return !post.isPrivate && post.owner.id != viewerID
  }
}

struct CommunitySharedByView: View {
  let post: CommunityPost
  let viewerID: Int64?
  let avatarURL: (CommunityPost.Owner.Avatar) -> URL
  let openProfile: ((CommunityPost.Owner) -> Void)?
  @State private var showsExplanation = false

  var body: some View {
    if case let .published(value) = post, !value.sharedBy.isEmpty {
      HStack(spacing: Constants.spacing) {
        Image(systemName: Constants.repost)
          .font(.subheadline.weight(.semibold))
          .frame(width: Constants.iconWidth, alignment: .trailing)
          .accessibilityHidden(true)
        attribution(value.sharedBy)
        Spacer(minLength: 0)
        infoButton()
      }
      .font(.footnote.weight(.medium))
      .foregroundStyle(.secondary)
      .buttonStyle(.plain)
      .padding(.bottom, Constants.gap)
    }
  }
}

private extension CommunitySharedByView {
  @ViewBuilder
  private func attribution(_ owners: [CommunityPost.Owner]) -> some View {
    if owners.count == 1, let owner = owners.first {
      if owner.id == viewerID {
        Text(.postRepostedByYou)
      } else {
        Button { openProfile?(owner) } label: {
          HStack(spacing: Constants.spacing) {
            avatar(owner)
            Text(.postSharedVia)
            Text(verbatim: owner.nickname).lineLimit(1).foregroundStyle(.primary)
          }
        }
        .disabled(openProfile == nil)
      }
    } else {
      Text(.postSharedVia)
      ScrollView(.horizontal) {
        HStack(spacing: Constants.spacing) {
          ForEach(owners.reversed(), id: \.id) { owner in
            Button { openProfile?(owner) } label: { avatar(owner) }
              .accessibilityLabel(Text(.postProfile(owner.nickname)))
              .disabled(openProfile == nil)
          }
        }
      }
      .scrollIndicators(.hidden)
    }
  }

  private func avatar(_ owner: CommunityPost.Owner) -> some View {
    CommunityAvatar(owner: owner, avatarURL: avatarURL)
      .frame(width: Constants.avatar, height: Constants.avatar)
  }

  private func infoButton() -> some View {
    Button { showsExplanation = true } label: {
      Image(systemName: Constants.info)
        .font(.subheadline)
        .frame(width: Constants.infoSize, height: Constants.infoSize)
        .contentShape(.rect)
    }
    .accessibilityLabel(Text(.postRepostInfo))
    .accessibilityIdentifier("community.repostInfo")
    .popover(isPresented: $showsExplanation) {
      VStack(alignment: .leading, spacing: Constants.spacing) {
        Text(.postRepostInfo).font(.headline)
        Text(.postRepostExplanation).font(.subheadline)
      }
      .foregroundStyle(.primary)
      .fixedSize(horizontal: false, vertical: true)
      .frame(idealWidth: Constants.infoWidth)
      .padding(Constants.padding)
      .presentationCompactAdaptation(.popover)
    }
  }
}

private enum Constants {
  static let spacing: CGFloat = 6
  static let gap: CGFloat = 4
  static let avatar: CGFloat = 22
  static let iconWidth: CGFloat = 34
  static let infoSize: CGFloat = 32
  static let infoWidth: CGFloat = 256
  static let padding: CGFloat = 18
  static let repost = "arrow.2.squarepath"
  static let info = "info.circle"
}
