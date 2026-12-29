import CommunityEditorFeature
import SwiftUI

public struct ProfileFormView: View {
  private let model: ProfileFormViewModel
  private let autofocus: Bool

  public init(model: ProfileFormViewModel, autofocus: Bool = false) {
    self.model = model
    self.autofocus = autofocus
  }

  public var body: some View {
    @Bindable var model = model
    VStack(alignment: .leading, spacing: ProfileFormLayout.sectionSpacing) {
      ProfileIdentityView(model: model, autofocus: autofocus)
      ProfileDescriptionView(model: model)
      ProfileInterestsView(model: model, interests: model.interests)
    }
    .sheet(item: $model.aboutDestination) { _ in
      NavigationStack { aboutEditor() }
    }
  }
}

private extension ProfileFormView {
  private func aboutEditor() -> some View {
    CommunityEditorView(viewModel: model.editor)
      .navigationTitle(.profileFormAbout)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .principal) {
          Text(.profileFormAbout).font(.headline).lineLimit(1)
        }
        ToolbarItem(placement: .topBarLeading) {
          Button(.profileFormAboutClose, systemImage: Constants.closeSymbol) {
            model.aboutDestination = nil
          }
          .labelStyle(.iconOnly)
        }
        ToolbarSpacer(.fixed, placement: .topBarLeading)
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .confirmationAction) {
          Button(.profileFormAboutDone, systemImage: Constants.doneSymbol) {
            model.aboutDestination = nil
          }
          .labelStyle(.iconOnly)
        }
      }
  }
}

enum ProfileFormField: Hashable { case name, bio, interest, website }

extension ProfileFormViewModel.ValidationError {
  var field: ProfileFormField {
    switch self {
    case .nameRequired, .nameTooLong: .name
    case .bioRequired, .bioTooLong: .bio
    case .websiteInvalid, .websiteTooLong: .website
    }
  }

  var message: LocalizedStringResource {
    switch self {
    case .nameRequired: .profileFormNameRequired
    case .nameTooLong: .profileFormNameTooLong
    case .bioRequired: .profileFormBioRequired
    case .bioTooLong: .profileFormBioTooLong
    case .websiteInvalid: .profileFormInvalidWebsite
    case .websiteTooLong: .profileFormWebsiteTooLong
    }
  }
}

private enum Constants {
  static let closeSymbol = "xmark"
  static let doneSymbol = "checkmark"
}
