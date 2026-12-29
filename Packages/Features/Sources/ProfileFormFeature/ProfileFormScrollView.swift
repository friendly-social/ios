import SwiftUI

public struct ProfileFormScrollView<Content: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var focusedInterestHeight: CGFloat?
  private let model: ProfileFormViewModel
  private let content: Content

  public init(model: ProfileFormViewModel, @ViewBuilder content: () -> Content) {
    self.model = model
    self.content = content()
  }

  public var body: some View {
    ScrollViewReader { proxy in
      scrollContent(using: proxy)
    }
    .background(Constants.background)
  }
}

struct ProfileFormFieldError: View {
  private let model: ProfileFormViewModel
  private let field: ProfileFormField

  init(model: ProfileFormViewModel, field: ProfileFormField) {
    self.model = model
    self.field = field
  }

  var body: some View {
    if let issue = model.validationError, issue.field == field {
      Text(issue.message)
        .font(.footnote)
        .foregroundStyle(.red)
    }
  }
}

struct InterestInputHeightKey: PreferenceKey {
  static var defaultValue: CGFloat? { nil }

  static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
    value = nextValue() ?? value
  }
}

private extension ProfileFormScrollView {
  private func scrollContent(using proxy: ScrollViewProxy) -> some View {
    ScrollView {
      content.padding(ProfileFormLayout.contentInset)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollDismissesKeyboard(.interactively)
    .onTapGesture(coordinateSpace: .global, perform: ProfileFormKeyboard.dismissOutsideInput)
    .onPreferenceChange(InterestInputHeightKey.self) { height in
      focusedInterestHeight = height
      guard height != nil else { return }
      reveal(.interest, anchor: .bottom, using: proxy)
    }
    .onScrollGeometryChange(for: CGFloat.self) { $0.visibleRect.height } action: { old, new in
      guard new < old, focusedInterestHeight != nil else { return }
      proxy.scrollTo(ProfileFormField.interest, anchor: .bottom)
    }
    .onChange(of: model.validationError) { _, issue in
      guard let issue else { return }
      reveal(issue.field, anchor: .center, using: proxy)
    }
  }

  private func reveal(_ field: ProfileFormField, anchor: UnitPoint, using proxy: ScrollViewProxy) {
    withAnimation(reduceMotion ? nil : .default) {
      proxy.scrollTo(field, anchor: anchor)
    }
  }
}

private enum Constants {
  static let background = Color(uiColor: .systemGroupedBackground)
}
