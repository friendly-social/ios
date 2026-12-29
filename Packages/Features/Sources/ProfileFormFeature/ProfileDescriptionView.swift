import CommunityEditorFeature
import SwiftUI

struct ProfileDescriptionView: View {
  private let model: ProfileFormViewModel

  init(model: ProfileFormViewModel) { self.model = model }

  var body: some View {
    ProfileFormSection(.profileFormAbout) {
      miniComposer()
      ProfileFormFieldError(model: model, field: .bio)
    }
    .id(ProfileFormField.bio)
  }
}

private extension ProfileDescriptionView {
  private func miniComposer() -> some View {
    VStack(alignment: .leading, spacing: ProfileFormLayout.rowSpacing) {
      HStack(alignment: .bottom, spacing: ProfileFormLayout.rowSpacing) {
        CommunityInlineEditorView(
          model: model.editor,
          placeholder: .profileFormDescriptionPlaceholder,
          isExpanded: model.isAboutPresented
        )
        expandButton()
      }
      Divider().accessibilityHidden(true)
      Text(.profileFormDescriptionCount(model.bioLength, model.bioLimit))
        .font(.caption.monospacedDigit())
        .foregroundStyle(model.isDescriptionOverLimit ? Color.red : .secondary)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
  }

  private func expandButton() -> some View {
    Button {
      ProfileFormKeyboard.dismiss()
      model.openAboutEditor()
    } label: { ProfileFormAccessoryIcon(systemName: Constants.expandSymbol).contentShape(.rect) }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(.profileFormAboutEdit))
    .accessibilityIdentifier("profileForm.expandAbout")
  }
}

private enum Constants {
  static let expandSymbol = "arrow.up.left.and.arrow.down.right"
}
