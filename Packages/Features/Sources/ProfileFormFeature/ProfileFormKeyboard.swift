import UIKit

@MainActor
enum ProfileFormKeyboard {
  static func dismiss() {
    keyWindow?.endEditing(true)
  }

  static func dismissOutsideInput(at location: CGPoint) {
    guard let window = keyWindow, let hit = window.hitTest(location, with: nil),
          !hit.isTextInputHit else { return }
    window.endEditing(true)
  }
}

private extension ProfileFormKeyboard {
  private static var keyWindow: UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first(where: \.isKeyWindow)
  }
}

private extension UIView {
  var isTextInputHit: Bool {
    self is UITextField || self is UITextView || superview?.isTextInputHit == true
  }
}
