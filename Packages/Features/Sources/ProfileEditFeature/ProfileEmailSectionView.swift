import AuthFeature
import ProfileFormFeature
import SwiftUI

struct ProfileEmailSectionView: View {
  private let model: ProfileEditViewModel
  @ScaledMetric(relativeTo: .body) private var rowHeight = Constants.rowHeight

  init(model: ProfileEditViewModel) { self.model = model }

  var body: some View {
    ProfileFormSection(.profileEditEmail) {
      if let email = model.email { linkedEmail(email) }
      else { EmailBindingPrompt(action: model.editEmail) }
    }
  }
}

private extension ProfileEmailSectionView {
  private func linkedEmail(_ email: String) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(verbatim: email).font(.body).frame(minHeight: rowHeight, alignment: .topLeading)
      Button(action: model.editEmail) {
        Text(.profileEditChangeEmail).frame(minHeight: rowHeight, alignment: .topLeading)
      }
      .buttonStyle(.plain)
      .foregroundStyle(.tint)
      unlinkButton()
      if model.unlinkFailed { Text(.profileEditUnlinkFailed).font(.footnote).foregroundStyle(.red) }
    }
  }

  private func unlinkButton() -> some View {
    @Bindable var model = model
    return Button(role: .destructive, action: model.requestUnlink) {
      HStack(spacing: ProfileFormLayout.rowSpacing) {
        Text(model.isUnlinking ? .profileEditUnlinking : .profileEditUnlinkEmail)
        if model.isUnlinking { ProgressView().controlSize(.small) }
      }
      .frame(minHeight: rowHeight, alignment: .topLeading)
    }
    .buttonStyle(.plain)
    .foregroundStyle(.red)
    .confirmationDialog(
      .profileEditUnlinkTitle,
      isPresented: $model.asksToUnlink,
      titleVisibility: .visible
    ) {
      Button(.profileEditUnlinkEmail, role: .destructive) { Task { await model.unlinkEmail() } }
    } message: { Text(.profileEditUnlinkMessage) }
  }
}

private enum Constants {
  static let rowHeight: CGFloat = 36
}
