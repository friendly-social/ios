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
  let avatarURL: (CommunityPost.Owner.Avatar) -> URL
  let openProfile: ((CommunityPost.Owner) -> Void)?

  var body: some View {
    if case let .published(published) = post, !published.sharedBy.isEmpty {
      HStack(spacing: Constants.spacing) {
        Text(.postSharedVia)
          .foregroundStyle(.secondary)
        ScrollView(.horizontal) {
          HStack(spacing: Constants.spacing) {
            ForEach(Array(published.sharedBy.reversed()), id: \.id) { owner in
              Button { openProfile?(owner) } label: {
                CommunityAvatar(owner: owner, avatarURL: avatarURL)
                  .frame(width: Constants.avatar, height: Constants.avatar)
              }
              .buttonStyle(.plain)
              .accessibilityLabel(Text(verbatim: owner.nickname))
              .disabled(openProfile == nil)
            }
          }
        }
        .scrollIndicators(.hidden)
      }
      .font(.caption)
    }
  }
}

private enum Constants {
  static let spacing: CGFloat = 6
  static let avatar: CGFloat = 22
}
