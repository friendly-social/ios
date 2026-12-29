import SwiftUI

public struct CommunityReplyField: View {
  private let editor: CommunityEditorViewModel
  private let placeholder: LocalizedStringResource
  private let autofocus: Bool

  public init(
    editor: CommunityEditorViewModel,
    placeholder: LocalizedStringResource,
    autofocus: Bool
  ) {
    self.editor = editor
    self.placeholder = placeholder
    self.autofocus = autofocus
  }

  public var body: some View {
    PhotoTextView(model: editor, autofocus: autofocus, compact: true)
      .overlay(alignment: .leading) {
        if editor.text.length == 0 {
          Text(placeholder)
            .foregroundStyle(.tertiary)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
      .accessibilityLabel(Text(placeholder))
  }
}
