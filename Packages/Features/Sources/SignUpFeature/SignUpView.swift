import AuthFeature
import ProfileRegistrationFeature
import SwiftUI

public struct SignUpView: View {
  @State private var model = SignUpViewModel()
  private let onSignUp: () -> Void
  private let onEmailLogin: () -> Void

  public init(onSignUp: @escaping () -> Void, onEmailLogin: @escaping () -> Void) {
    self.onSignUp = onSignUp
    self.onEmailLogin = onEmailLogin
  }

  public var body: some View {
    NavigationStack {
      welcomeView()
        .navigationDestination(item: $model.destination) { destination in
          switch destination {
          case .emailLogin: EmailLoginView(onSuccess: onEmailLogin)
          case .registration:
            ProfileRegistrationView(onComplete: onSignUp, onClose: model.closeDestination)
          }
        }
    }
  }
}

private extension SignUpView {
  private func welcomeView() -> some View {
    VStack(spacing: 0) {
      Spacer()
      Text(.appName)
        .font(.system(size: Constants.titleSize, weight: .black))
        .minimumScaleFactor(Constants.titleScale)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
      Spacer()
      welcomeButtons()
    }
    .background { FriendlyAuroraBackground() }
    .toolbarVisibility(.hidden, for: .navigationBar)
    .preferredColorScheme(.dark)
  }

  private func welcomeButtons() -> some View {
    VStack(spacing: Constants.buttonSpacing) {
      Button(action: model.showEmailLogin) { actionLabel(.signUpEmailLogin) }
        .buttonStyle(.glassProminent)
        .tint(.white)
        .foregroundStyle(.black)
      Button(action: model.showRegistration) { actionLabel(.signUpSignUp) }
        .buttonStyle(.glass)
        .tint(.white)
        .foregroundStyle(.white)
    }
    .buttonBorderShape(.capsule)
    .controlSize(.large)
    .font(.headline)
    .padding(.horizontal, Constants.horizontalInset)
    .padding(.bottom, Constants.bottomInset)
  }

  private func actionLabel(_ title: LocalizedStringResource) -> some View {
    Text(title).frame(maxWidth: .infinity).contentShape(.rect)
  }
}

private enum Constants {
  static let titleSize: CGFloat = 64
  static let titleScale = 0.6
  static let buttonSpacing: CGFloat = 12
  static let horizontalInset: CGFloat = 24
  static let bottomInset: CGFloat = 28
}
