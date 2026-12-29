import SwiftUI

struct ProfileFormAccessoryIcon: View {
  private let systemName: String
  @ScaledMetric(relativeTo: .body) private var iconSize = Constants.iconSize

  init(systemName: String) { self.systemName = systemName }

  var body: some View {
    Image(systemName: systemName)
      .resizable()
      .scaledToFit()
      .fontWeight(.medium)
      .foregroundStyle(.tint)
      .frame(width: iconSize, height: iconSize)
      .frame(
        minWidth: ProfileFormLayout.minimumTapHeight,
        minHeight: ProfileFormLayout.minimumTapHeight,
        alignment: .bottomTrailing
      )
      .accessibilityHidden(true)
  }
}

private enum Constants {
  static let iconSize: CGFloat = 18
}
