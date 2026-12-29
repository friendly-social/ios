import SwiftUI
import UIKit

struct InterestTextFieldView: UIViewRepresentable {
  @Binding private var text: String
  private let placeholder: LocalizedStringResource
  private let normalizeEdit: (NSRange, String) -> String
  private let onSubmit: () -> Void
  private let onFocusChange: (Bool) -> Void

  init(
    text: Binding<String>,
    placeholder: LocalizedStringResource,
    normalizeEdit: @escaping (NSRange, String) -> String,
    onSubmit: @escaping () -> Void,
    onFocusChange: @escaping (Bool) -> Void
  ) {
    _text = text
    self.placeholder = placeholder
    self.normalizeEdit = normalizeEdit
    self.onSubmit = onSubmit
    self.onFocusChange = onFocusChange
  }

  func makeUIView(context: Context) -> UITextField {
    let field = UITextField()
    field.font = .preferredFont(forTextStyle: .body)
    field.adjustsFontForContentSizeCategory = true
    field.textColor = .label
    field.borderStyle = .none
    field.returnKeyType = .done
    field.contentVerticalAlignment = .bottom
    field.accessibilityLabel = String(localized: placeholder)
    field.accessibilityIdentifier = Constants.inputIdentifier
    field.delegate = context.coordinator
    field.addTarget(
      context.coordinator,
      action: #selector(Coordinator.textChanged(_:)),
      for: .editingChanged
    )
    return field
  }

  func updateUIView(_ field: UITextField, context: Context) {
    context.coordinator.parent = self
    field.isEnabled = context.environment.isEnabled
    if field.text != text, field.markedTextRange == nil { field.text = text }
    field.attributedPlaceholder = NSAttributedString(
      string: String(localized: placeholder),
      attributes: [.foregroundColor: UIColor(ProfileFormInputStyle.placeholderColor)]
    )
  }

  func sizeThatFits(
    _ proposal: ProposedViewSize,
    uiView: UITextField,
    context: Context
  ) -> CGSize? {
    guard let font = uiView.font else { return nil }
    let proposedWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil }
    let width = proposedWidth ?? uiView.intrinsicContentSize.width
    return CGSize(width: max(0, width), height: font.lineHeight)
  }

  static func dismantleUIView(_ field: UITextField, coordinator: Coordinator) {
    field.delegate = nil
    field.resignFirstResponder()
  }

  func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

  final class Coordinator: NSObject, UITextFieldDelegate {
    var parent: InterestTextFieldView

    init(parent: InterestTextFieldView) { self.parent = parent }

    func textFieldDidBeginEditing(_ textField: UITextField) { parent.onFocusChange(true) }

    func textFieldDidEndEditing(_ textField: UITextField) { parent.onFocusChange(false) }

    func textField(
      _ textField: UITextField,
      shouldChangeCharactersIn range: NSRange,
      replacementString string: String
    ) -> Bool {
      guard textField.markedTextRange == nil else { return true }
      let source = textField.text ?? ""
      guard let stringRange = Range(range, in: source) else { return false }
      let proposed = source.replacingCharacters(in: stringRange, with: string)
      let normalized = parent.normalizeEdit(range, string)
      guard normalized != proposed else { return true }
      parent.text = normalized
      textField.text = parent.text
      return false
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
      guard textField.markedTextRange == nil else { return true }
      parent.text = textField.text ?? ""
      parent.onSubmit()
      return false
    }
  }
}

private extension InterestTextFieldView.Coordinator {
  @objc func textChanged(_ field: UITextField) {
    guard field.markedTextRange == nil else { return }
    let source = field.text ?? ""
    parent.text = source
    if parent.text != source { field.text = parent.text }
  }
}

private enum Constants {
  static let inputIdentifier = "profile.interest.input"
}
