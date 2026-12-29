import Flow
import FriendlyUIKit
import SwiftUI

struct ProfileInterestsView: View {
  private let model: ProfileFormViewModel
  private let interests: [String]
  @State private var isInterestFocused = false
  @State private var interestsHeight: CGFloat = 0

  init(model: ProfileFormViewModel, interests: [String]) {
    self.model = model
    self.interests = interests
  }

  var body: some View {
    ProfileFormSection(.profileFormInterests) {
      VStack(alignment: .leading, spacing: 0) {
        if !interests.isEmpty { chips() }
        if model.canAddMoreInterests { addInterestRow() }
        if let message = interestError {
          Text(message)
            .font(.footnote)
            .foregroundStyle(.red)
        }
      }
    }
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { interestsHeight = $0 }
    .preference(
      key: InterestInputHeightKey.self,
      value: isInterestFocused && model.canAddMoreInterests ? interestsHeight : nil
    )
    .onChange(of: model.canAddMoreInterests) { _, canAddMore in
      guard !canAddMore else { return }
      if isInterestFocused { ProfileFormKeyboard.dismiss() }
      isInterestFocused = false
    }
  }
}

private extension ProfileInterestsView {
  private func chips() -> some View {
    HFlow(
      horizontalAlignment: .leading,
      verticalAlignment: .top,
      horizontalSpacing: ProfileFormLayout.rowSpacing,
      verticalSpacing: ProfileFormLayout.rowSpacing
    ) {
      ForEach(interests, id: \.self) { interest in
        ChipView(text: interest, isRemovable: true) { model.removeInterest(interest) }
          .accessibilityLabel(Text(.profileFormRemoveInterest(interest)))
      }
    }
  }

  private func addInterestRow() -> some View {
    VStack(spacing: ProfileFormLayout.rowSpacing) {
      HStack(alignment: .bottom, spacing: ProfileFormLayout.rowSpacing) {
        interestTextField()
        addInterestButton()
      }
      Divider().accessibilityHidden(true)
    }
    .id(ProfileFormField.interest)
  }

  private func interestTextField() -> some View {
    InterestTextFieldView(
      text: Binding(get: { model.interest }, set: model.updateInterest),
      placeholder: .profileFormInterestPlaceholder,
      normalizeEdit: model.normalizedInterestEdit,
      onSubmit: model.addInterest,
      onFocusChange: {
        isInterestFocused = $0
        model.interestFocusChanged($0)
      }
    )
    .frame(
      maxWidth: .infinity,
      minHeight: ProfileFormLayout.minimumTapHeight,
      alignment: .bottomLeading
    )
  }

  private func addInterestButton() -> some View {
    Button(action: model.addInterest) {
      ProfileFormAccessoryIcon(systemName: Constants.addSymbol)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .foregroundStyle(Color.accentColor)
    .disabled(!model.canAddInterest)
    .accessibilityLabel(Text(.profileFormAddInterest))
  }

  private var interestError: LocalizedStringResource? {
    switch model.interestError {
    case .tooLong: .profileFormInterestTooLong
    case .tooMany: .profileFormTooManyInterests
    case nil: nil
    }
  }
}

private enum Constants {
  static let addSymbol = "plus"
}
