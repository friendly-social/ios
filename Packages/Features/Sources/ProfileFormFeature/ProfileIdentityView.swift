import FriendlyUIKit
import LinkEditorFeature
import PhotosUI
import SwiftUI
import UIKit

struct ProfileIdentityView: View {
  private let model: ProfileFormViewModel
  private let autofocus: Bool
  @Environment(\.dynamicTypeSize) private var dynamicType
  @State private var selectedPhoto: PhotosPickerItem?

  init(model: ProfileFormViewModel, autofocus: Bool) {
    self.model = model
    self.autofocus = autofocus
  }

  var body: some View {
    @Bindable var model = model
    VStack(alignment: .leading, spacing: ProfileFormLayout.smallSpacing) {
      identityRow()
      if model.avatarImportFailed {
        Text(.profileFormAvatarImportFailed).font(.footnote).foregroundStyle(.red)
      }
    }
    .photosPicker(
      isPresented: $model.isAvatarPickerPresented,
      selection: $selectedPhoto,
      matching: .images
    )
    .task(id: selectedPhoto) {
      guard let item = selectedPhoto else { return }
      await model.importAvatar(item)
      if !Task.isCancelled { selectedPhoto = nil }
    }
    .linkEditor(model.websiteEditor, onDismiss: model.cancelWebsiteEditing)
  }
}

private extension ProfileIdentityView {
  private func identityRow() -> some View {
    let layout = dynamicType.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: ProfileFormLayout.contentInset))
      : AnyLayout(HStackLayout(alignment: .profileNameTop, spacing: ProfileFormLayout.contentInset))
    return layout {
      avatarMenu().alignmentGuide(.profileNameTop) { $0[.top] }
      identityFields()
    }
  }

  private func avatarMenu() -> some View {
    Menu {
      Button(.profileFormChoosePhoto, action: model.openAvatarPicker)
      if model.canRemoveAvatar {
        Button(.profileFormRemovePhoto, role: .destructive, action: model.removeAvatar)
      }
    } label: {
      avatarView().overlay(alignment: .bottomTrailing) { avatarBadge() }
    }
    .accessibilityLabel(Text(.profileFormChangePhoto))
    .disabled(model.isImportingAvatar)
  }

  @ViewBuilder
  private func avatarView() -> some View {
    if let data = model.previewAvatarData, let image = UIImage(data: data) {
      Image(uiImage: image).resizable().scaledToFill()
        .frame(width: Constants.avatarSize, height: Constants.avatarSize).clipShape(.circle)
    } else { AvatarView(url: model.avatarURL, size: Constants.avatarSize) }
  }

  private func avatarBadge() -> some View {
    Group {
      if model.isImportingAvatar { ProgressView().controlSize(.mini) }
      else { Image(systemName: Constants.cameraSymbol).font(.caption.weight(.semibold)) }
    }
    .frame(width: Constants.badgeSize, height: Constants.badgeSize)
    .background(.regularMaterial, in: .circle)
    .accessibilityHidden(true)
  }

  private func identityFields() -> some View {
    VStack(alignment: .leading, spacing: ProfileFormLayout.smallSpacing) {
      Text(.profileFormName).font(.caption).foregroundStyle(.secondary)
      nameField()
      ProfileFormFieldError(model: model, field: .name)
      websiteButton().id(ProfileFormField.website)
      ProfileFormFieldError(model: model, field: .website)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func nameField() -> some View {
    VStack(alignment: .leading, spacing: ProfileFormLayout.rowSpacing) {
      ProfileNameInputView(
        text: Binding(get: { model.name }, set: model.updateName),
        autofocus: autofocus,
        normalizeEdit: model.normalizedNameEdit,
        onFocusChange: model.nameFocusChanged
      )
      .frame(maxWidth: .infinity, alignment: .leading)
      .overlay(alignment: .topLeading) {
        if model.name.isEmpty {
          Text(.profileFormNamePlaceholder)
            .foregroundStyle(ProfileFormInputStyle.placeholderColor)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
      Divider().accessibilityHidden(true)
    }
    .alignmentGuide(.profileNameTop) { $0[.top] }
    .id(ProfileFormField.name)
  }

  private func websiteButton() -> some View {
    Button(action: model.openWebsiteEditor) {
      HStack(spacing: ProfileFormLayout.rowSpacing) {
        Image(systemName: Constants.linkSymbol).accessibilityHidden(true)
        if model.website.isEmpty { Text(.profileFormAddWebsite) }
        else { Text(verbatim: model.website).lineLimit(Constants.websiteLineLimit) }
      }
      .font(.subheadline)
      .frame(minHeight: ProfileFormLayout.minimumTapHeight, alignment: .leading)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .foregroundStyle(.tint)
    .accessibilityIdentifier("profileForm.website")
  }
}

private extension VerticalAlignment {
  static let profileNameTop = VerticalAlignment(ProfileNameAlignment.self)
}

private enum ProfileNameAlignment: AlignmentID {
  static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
}

private enum Constants {
  static let avatarSize: CGFloat = 72
  static let badgeSize: CGFloat = 24
  static let websiteLineLimit = 2
  static let cameraSymbol = "camera.fill"
  static let linkSymbol = "link"
}
