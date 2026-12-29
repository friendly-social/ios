import Observation

@MainActor @Observable
final class SignUpViewModel {
  enum Destination: Hashable, Identifiable {
    case emailLogin, registration
    var id: Self { self }
  }

  var destination: Destination?

  func showEmailLogin() { destination = .emailLogin }
  func showRegistration() { destination = .registration }
  func closeDestination() { destination = nil }
}
