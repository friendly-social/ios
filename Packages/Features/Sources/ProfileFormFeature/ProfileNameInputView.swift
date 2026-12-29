import SwiftUI
import UIKit

struct ProfileNameInputView: UIViewRepresentable {
  @Binding private var text: String
  private let normalizeEdit: (NSRange, String) -> String
  private let autofocus: Bool
  private let onFocusChange: (Bool) -> Void

  init(
    text: Binding<String>,
    autofocus: Bool,
    normalizeEdit: @escaping (NSRange, String) -> String,
    onFocusChange: @escaping (Bool) -> Void
  ) {
    _text = text
    self.autofocus = autofocus
    self.normalizeEdit = normalizeEdit
    self.onFocusChange = onFocusChange
  }

  func makeUIView(context: Context) -> ProfileNameTextArea {
    let view = ProfileNameTextArea()
    view.autofocus = autofocus
    view.font = .preferredFont(forTextStyle: .body)
    view.adjustsFontForContentSizeCategory = true
    view.textColor = .label
    view.backgroundColor = .clear
    view.textContainerInset = .zero
    view.textContainer.lineFragmentPadding = 0
    view.isScrollEnabled = false
    view.textContentType = .nickname
    view.autocorrectionType = .no
    view.returnKeyType = .done
    view.accessibilityIdentifier = Constants.identifier
    view.accessibilityLabel = String(localized: .profileFormName)
    view.delegate = context.coordinator
    return view
  }

  func updateUIView(_ view: ProfileNameTextArea, context: Context) {
    context.coordinator.parent = self
    view.isEditable = context.environment.isEnabled
    if view.text != text, view.markedTextRange == nil { view.text = text }
  }

  func sizeThatFits(
    _ proposal: ProposedViewSize,
    uiView: ProfileNameTextArea,
    context: Context
  ) -> CGSize? {
    guard let width = proposal.width, width.isFinite else { return nil }
    let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
    return CGSize(width: width, height: fitting.height)
  }

  func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

  static func dismantleUIView(_ view: ProfileNameTextArea, coordinator: Coordinator) {
    view.delegate = nil
    view.resignFirstResponder()
  }

  final class Coordinator: NSObject, UITextViewDelegate {
    var parent: ProfileNameInputView
    init(parent: ProfileNameInputView) { self.parent = parent }

    func textViewDidBeginEditing(_ textView: UITextView) { parent.onFocusChange(true) }
    func textViewDidEndEditing(_ textView: UITextView) { parent.onFocusChange(false) }

    func textViewDidChange(_ textView: UITextView) {
      guard textView.markedTextRange == nil else { return }
      let source = textView.text ?? ""
      let previousSelection = textView.selectedRange.location
      parent.text = source
      guard parent.text != source else { return }
      textView.text = parent.text
      let offset = previousSelection + parent.text.utf16.count - source.utf16.count
      textView.selectedRange = NSRange(
        location: max(0, min(parent.text.utf16.count, offset)),
        length: 0
      )
    }

    func textView(
      _ textView: UITextView,
      shouldChangeTextIn range: NSRange,
      replacementText text: String
    ) -> Bool {
      guard textView.markedTextRange == nil else { return true }
      if text == "\n" {
        textView.resignFirstResponder()
        return false
      }
      let source = textView.text ?? ""
      guard let stringRange = Range(range, in: source) else { return false }
      let proposed = source.replacingCharacters(in: stringRange, with: text)
      let normalized = parent.normalizeEdit(range, text)
      guard normalized != proposed else { return true }
      parent.text = normalized
      textView.text = parent.text
      let lengthChange = parent.text.utf16.count - proposed.utf16.count
      let offset = range.location + text.utf16.count + lengthChange
      textView.selectedRange = NSRange(
        location: max(0, min(parent.text.utf16.count, offset)),
        length: 0
      )
      return false
    }
  }
}

final class ProfileNameTextArea: UITextView {
  var autofocus = false
  private var didAutofocus = false

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard window != nil, autofocus, !didAutofocus else { return }
    didAutofocus = true
    becomeFirstResponder()
  }
}

private enum Constants {
  static let identifier = "profileForm.name"
}
