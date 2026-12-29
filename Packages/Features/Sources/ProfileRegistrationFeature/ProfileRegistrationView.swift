import ProfileFormFeature
import SwiftUI

public struct ProfileRegistrationView: View {
  @State private var model: ProfileRegistrationViewModel

  public init(onComplete: @escaping () -> Void, onClose: @escaping () -> Void) {
    _model = State(
      initialValue: ProfileRegistrationViewModel(onComplete: onComplete, onClose: onClose)
    )
  }

  public var body: some View {
    ProfileFormScrollView(model: model.form) {
      contentView().disabled(model.isBusy)
    }
    .navigationTitle(.registrationTitle)
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden()
    .toolbarVisibility(.visible, for: .navigationBar)
    .toolbar { toolbarContent() }
    .interactiveDismissDisabled(model.blocksInteractiveDismissal)
    .task { model.start() }
  }
}

private extension ProfileRegistrationView {
  private func contentView() -> some View {
    VStack(alignment: .leading, spacing: ProfileFormLayout.sectionSpacing) {
      Text(.registrationRequiredHint).font(.footnote).foregroundStyle(.secondary)
      ProfileFormView(model: model.form, autofocus: true)
      submissionSection()
    }
  }

  @ToolbarContentBuilder
  private func toolbarContent() -> some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      Button(action: model.close) {
        Label(.registrationClose, systemImage: Constants.closeSymbol).labelStyle(.iconOnly)
      }
      .disabled(model.isBusy)
      .confirmationDialog(.registrationDiscardTitle, isPresented: $model.asksToDiscard) {
        Button(.registrationDiscard, role: .destructive, action: model.discard)
      } message: { Text(.registrationDiscardMessage) }
    }
  }

  private func submissionSection() -> some View {
    VStack(spacing: ProfileFormLayout.rowSpacing) {
      if model.submissionFailed { Text(.registrationFailed).font(.footnote).foregroundStyle(.red) }
      Button { Task { await model.submit() } } label: {
        HStack(spacing: ProfileFormLayout.rowSpacing) {
          if model.isSubmitting { ProgressView().tint(.white) }
          Text(model.isSubmitting ? .registrationSubmitting : .registrationSubmit)
        }
      }
      .buttonStyle(ProfileFormActionStyle(isWorking: model.isSubmitting))
      .disabled(!model.canSubmit)
    }
  }
}

private enum Constants {
  static let closeSymbol = "xmark"
}
