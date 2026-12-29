import SwiftUI

public struct ChipView: View {
  @Environment(\.colorScheme) private var colorScheme
  private let text: String
  private let isSelected: Bool
  private let isRemovable: Bool
  private let action: () -> Void

  public init(
    text: String,
    isSelected: Bool = true,
    isRemovable: Bool = false,
    action: @escaping () -> Void = {}
  ) {
    self.text = text
    self.isSelected = isSelected
    self.isRemovable = isRemovable
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      HStack(alignment: .firstTextBaseline, spacing: Constants.spacing) {
        Text(verbatim: text)
        if isRemovable { Image(systemName: Constants.removeSymbol).accessibilityHidden(true) }
      }
      .font(.subheadline)
      .padding(
        .horizontal,
        isRemovable ? Constants.editorHorizontalInset : Constants.horizontalInset
      )
      .padding(.vertical, isRemovable ? Constants.editorVerticalInset : Constants.verticalInset)
      .background(pastelColor.opacity(isSelected ? 1 : Constants.unselectedOpacity), in: .capsule)
      .foregroundStyle(.primary.opacity(isSelected ? 1 : Constants.unselectedOpacity))
    }
    .buttonStyle(.plain)
  }
}

private extension ChipView {
  private var pastelColor: Color {
    let colors = colorScheme == .dark ? Constants.darkColors : Constants.lightColors
    let hash = text.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0x7FFF_FFFF }
    return colors[hash % colors.count]
  }
}

private enum Constants {
  static let spacing: CGFloat = 4
  static let horizontalInset: CGFloat = 16
  static let verticalInset: CGFloat = 8
  static let editorHorizontalInset: CGFloat = 12
  static let editorVerticalInset: CGFloat = 6
  static let unselectedOpacity = 0.5
  static let removeSymbol = "xmark"
  static let lightColors: [Color] = [
    .init(red: 1, green: 0.70, blue: 0.70), .init(red: 1, green: 0.85, blue: 0.60),
    .init(red: 1, green: 0.95, blue: 0.70), .init(red: 0.80, green: 1, blue: 0.70),
    .init(red: 0.70, green: 1, blue: 0.85), .init(red: 0.70, green: 0.90, blue: 1),
    .init(red: 0.80, green: 0.75, blue: 1), .init(red: 0.95, green: 0.75, blue: 1),
    .init(red: 1, green: 0.75, blue: 0.90), .init(red: 0.90, green: 0.85, blue: 0.75),
  ]
  static let darkColors: [Color] = [
    .init(red: 0.60, green: 0.25, blue: 0.25), .init(red: 0.60, green: 0.40, blue: 0.20),
    .init(red: 0.55, green: 0.50, blue: 0.20), .init(red: 0.35, green: 0.50, blue: 0.25),
    .init(red: 0.25, green: 0.50, blue: 0.40), .init(red: 0.25, green: 0.40, blue: 0.60),
    .init(red: 0.35, green: 0.30, blue: 0.55), .init(red: 0.50, green: 0.30, blue: 0.55),
    .init(red: 0.60, green: 0.30, blue: 0.45), .init(red: 0.50, green: 0.40, blue: 0.30),
  ]
}
