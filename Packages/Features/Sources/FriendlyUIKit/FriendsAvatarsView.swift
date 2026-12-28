import SwiftUI

public struct FriendsAvatarsView: View {
  private let preview: FriendsPreview
  private let style: Style

  public enum Style {
    case profile
    case discovery(others: LocalizedStringResource)
  }

  public init(preview: FriendsPreview, style: Style) {
    self.style = style
    self.preview = preview
  }

  public var body: some View {
    switch style {
    case .profile:
      HStack(spacing: -Constants.profileOverlap) {
        ForEach(preview.avatars) { avatar in
          AvatarView(url: avatar.url, size: Constants.profileSize)
            .overlay {
              Circle().strokeBorder(Color(uiColor: .systemBackground), lineWidth: Constants.border)
            }
        }
      }
      .accessibilityHidden(true)
    case let .discovery(others):
      discoveryView(others: others)
    }
  }
}

private extension FriendsAvatarsView {
  private func discoveryView(others: LocalizedStringResource) -> some View {
    ViewThatFits(in: .horizontal) {
      ForEach(preview.avatars.indices.reversed(), id: \.self) { index in
        HStack(spacing: Constants.labelSpacing) {
          discoveryAvatars(count: index + 1)
          if preview.hasOthers || index + 1 < preview.avatars.count {
            Text(others)
              .font(.caption.weight(.semibold))
              .lineLimit(1)
              .minimumScaleFactor(Constants.minimumTextScale)
              .padding(.trailing, Constants.labelInset)
          }
        }
      }
    }
    .padding(Constants.stackPadding)
    .background { Color.clear.glassEffect(.regular.tint(.gray.opacity(Constants.glassTint))) }
    .clipShape(.capsule)
    .accessibilityHidden(true)
  }

  private func discoveryAvatars(count: Int) -> some View {
    HStack(spacing: -Constants.avatarOverlap) {
      ForEach(preview.avatars.prefix(count)) { avatar in
        AvatarView(url: avatar.url, size: Constants.avatarSize)
          .padding(Constants.avatarPadding)
          .background(.ultraThinMaterial, in: .circle)
      }
    }
  }
}

private enum Constants {
  static let profileOverlap: CGFloat = 10
  static let profileSize: CGFloat = 36
  static let border: CGFloat = 1
  static let labelSpacing: CGFloat = 6
  static let labelInset: CGFloat = 12
  static let avatarSize: CGFloat = 40
  static let avatarOverlap: CGFloat = 21
  static let avatarPadding: CGFloat = 3
  static let stackPadding: CGFloat = 2
  static let glassTint: Double = 0.2
  static let minimumTextScale: CGFloat = 0.6
}
