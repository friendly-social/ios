import SwiftUI

struct CommunitySectionHeader: View {
  enum Style { case discussion, profile }

  let title: LocalizedStringResource
  var style: Style = .discussion

  var body: some View {
    VStack(spacing: 0) {
      Divider()
      Text(title)
        .font(.headline)
        .frame(
          maxWidth: .infinity,
          minHeight: style == .discussion ? Constants.minimumHeight : nil,
          alignment: .leading
        )
        .padding(.top, style == .profile ? Constants.inset : 0)
        .padding(.horizontal, Constants.inset)
        .accessibilityAddTraits(.isHeader)
      if style == .discussion { Divider() }
    }
  }
}

private enum Constants {
  static let inset: CGFloat = 16
  static let minimumHeight: CGFloat = 52
}
