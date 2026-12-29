import SwiftUI

public struct ProfileFormActionStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled
  @ScaledMetric(relativeTo: .body) private var height = ProfileFormLayout.primaryActionHeight
  private let isWorking: Bool

  public init(isWorking: Bool = false) {
    self.isWorking = isWorking
  }

  public func makeBody(configuration: Configuration) -> some View {
    let isProminent = isEnabled || isWorking
    configuration.label
      .font(.headline)
      .multilineTextAlignment(.center)
      .foregroundStyle(
        isProminent ? Color.white : Color.primary.opacity(Constants.inactiveLabelOpacity)
      )
      .padding(.horizontal, ProfileFormLayout.contentInset)
      .frame(maxWidth: .infinity, minHeight: height)
      .background(isProminent ? Constants.tint : .clear, in: .capsule)
      .overlay {
        Capsule().strokeBorder(isProminent ? .clear : Constants.outline)
      }
      .contentShape(.capsule)
      .opacity(configuration.isPressed ? Constants.pressedOpacity : 1)
  }
}

private enum Constants {
  static let tint = Color(uiColor: .systemBlue).mix(with: .black, by: 0.18)
  static let outline = Color(uiColor: .opaqueSeparator)
  static let inactiveLabelOpacity = 0.66
  static let pressedOpacity = 0.85
}
