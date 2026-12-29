import SwiftUI

public struct ProfileFormSection<Content: View>: View {
  private let title: LocalizedStringResource
  private let content: Content

  public init(_ title: LocalizedStringResource, @ViewBuilder content: () -> Content) {
    self.title = title
    self.content = content()
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: ProfileFormLayout.headingSpacing) {
      Text(title)
        .font(.title3.weight(.semibold))
        .accessibilityAddTraits(.isHeader)
      content
    }
  }
}

public enum ProfileFormLayout {
  static let contentInset: CGFloat = 16
  public static let sectionSpacing: CGFloat = 20
  static let headingSpacing: CGFloat = 8
  static let smallSpacing: CGFloat = 4
  public static let rowSpacing: CGFloat = 8
  static let minimumTapHeight: CGFloat = 44
  static let primaryActionHeight: CGFloat = 52
}

enum ProfileFormInputStyle {
  static let placeholderColor = Color.primary.opacity(0.62)
}
