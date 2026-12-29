import AuthFeature
import Models
import ProfileFormFeature
import SwiftUI

public struct ProfileEditView: View {
  @State private var model: ProfileEditViewModel

  public init(profileInfo: ProfileInfo, onComplete: @escaping () -> Void) {
    _model = State(initialValue: ProfileEditViewModel(profile: profileInfo, onComplete: onComplete))
  }

  public var body: some View {
    NavigationStack {
      contentView()
        .navigationTitle(.profileEditTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent() }
        .navigationDestination(item: $model.navigationDestination) { _ in
          EmailBindingView(
            onLinked: model.emailLinked,
            onFinish: model.finishEmail,
            finishTitle: .profileEditBackToEditing
          )
        }
    }
    .interactiveDismissDisabled(model.blocksInteractiveDismissal)
    .task { model.start() }
  }
}

private extension ProfileEditView {
  private func contentView() -> some View {
    ProfileFormScrollView(model: model.form) {
      VStack(alignment: .leading, spacing: ProfileFormLayout.sectionSpacing) {
        ProfileFormView(model: model.form)
        ProfileEmailSectionView(model: model)
        saveSection()
      }
      .disabled(model.isBusy)
    }
  }

  @ToolbarContentBuilder
  private func toolbarContent() -> some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      Button(action: model.close) {
        Label(.profileEditClose, systemImage: Constants.closeSymbol).labelStyle(.iconOnly)
      }
      .disabled(model.isBusy)
      .confirmationDialog(.profileEditDiscardTitle, isPresented: $model.asksToDiscard) {
        Button(.profileEditDiscard, role: .destructive, action: model.discard)
      } message: { Text(.profileEditDiscardMessage) }
    }
  }

  private func saveSection() -> some View {
    VStack(spacing: ProfileFormLayout.rowSpacing) {
      if model.saveFailed { Text(.profileEditSaveFailed).font(.footnote).foregroundStyle(.red) }
      Button { Task { await model.save() } } label: {
        HStack(spacing: ProfileFormLayout.rowSpacing) {
          if model.isSaving {
            ProgressView().controlSize(.small).tint(.white).frame(height: .zero)
          }
          Text(model.isSaving ? .profileEditSaving : .profileEditSave)
        }
        .frame(maxWidth: .infinity)
      }
      .buttonStyle(.glassProminent)
      .controlSize(.large)
      .disabled(!model.canSave)
    }
  }
}

private enum Constants {
  static let closeSymbol = "xmark"
}
