import FriendlyUIKit
import SwiftUI

public struct EmailBindingPrompt: View {
  private let action: () -> Void

  public init(action: @escaping () -> Void) { self.action = action }

  public var body: some View {
    ActionCard(
      title: .profileEditBindEmailButton,
      message: .emailBindingPromptHint,
      systemImage: Constants.mailSymbol,
      backgroundColor: Color(.emailBindingCardBackground),
      foregroundColor: .accentColor,
      action: action
    )
  }
}

private enum Constants {
  static let mailSymbol = "envelope"
}
