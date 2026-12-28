import SwiftUI
import UIKit

struct MarkdownSourceTextView: UIViewRepresentable {
  let model: CommunityEditorViewModel
  let suggestionHeight: CGFloat

  func makeUIView(context: Context) -> UITextView {
    let view = UITextView(usingTextLayoutManager: true)
    view.font = UIFontMetrics(forTextStyle: .body).scaledFont(
      for: .monospacedSystemFont(ofSize: Constants.fontSize, weight: .regular)
    )
    view.adjustsFontForContentSizeCategory = true
    view.autocapitalizationType = .none
    view.autocorrectionType = .no
    view.accessibilityIdentifier = "community.markdownEditor"
    view.delegate = context.coordinator
    model.sourceTextView = view
    Task { @MainActor [weak view] in view?.becomeFirstResponder() }
    return view
  }

  func updateUIView(_ view: UITextView, context: Context) {
    if view.text != model.markdown {
      let selection = model.sourceSelection
      view.text = model.markdown
      if let selection, NSMaxRange(selection) <= view.textStorage.length {
        view.selectedRange = selection
      }
    }
    if let caret = model.consumeRequestedSourceCaret() {
      view.selectedRange = NSRange(location: min(caret, view.textStorage.length), length: 0)
      Task { @MainActor [weak view] in
        guard let view, view.window != nil else { return }
        view.becomeFirstResponder()
        view.scrollRangeToVisible(view.selectedRange)
      }
    }
    view.reserveSpaceBelowCaret(forSuggestions: suggestionHeight)
  }

  func makeCoordinator() -> Coordinator { Coordinator(model: model) }

  static func dismantleUIView(_ view: UITextView, coordinator: Coordinator) {
    view.resignFirstResponder()
    view.delegate = nil
    guard coordinator.model.sourceTextView === view else { return }
    coordinator.model.sourceTextView = nil
    coordinator.model.sourceSelection = nil
  }

  final class Coordinator: NSObject, UITextViewDelegate {
    let model: CommunityEditorViewModel

    init(model: CommunityEditorViewModel) { self.model = model }

    func textViewDidChange(_ textView: UITextView) {
      model.loadSource(textView.text)
      textViewDidChangeSelection(textView)
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
      textViewDidChangeSelection(textView)
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
      guard textView.isFirstResponder else { return }
      model.sourceSelection = textView.markedTextRange == nil ? textView.selectedRange : nil
      model.updateVisibleCaret(in: textView)
    }

    func textViewDidEndEditing(_ textView: UITextView) { model.sourceSelection = nil }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
      if let view = scrollView as? UITextView { model.updateVisibleCaret(in: view) }
    }
  }
}

private enum Constants {
  static let fontSize: CGFloat = 17
}
