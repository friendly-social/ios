import SwiftUI

package extension View {
  func communityPostSheet(_ model: CommunityViewModel?) -> some View {
    modifier(CommunityPostSheet(model: model))
  }
}

private struct CommunityPostSheet: ViewModifier {
  let model: CommunityViewModel?

  func body(content: Content) -> some View {
    content.sheet(item: destination) { route in
      sheetView(route).presentationDetents([.large])
    }
  }
}

private extension CommunityPostSheet {
  private var destination: Binding<CommunityViewModel.Destination?> {
    Binding(get: { model?.sheetDestination }, set: { model?.sheetDestination = $0 })
  }

  @ViewBuilder
  private func sheetView(_ destination: CommunityViewModel.Destination) -> some View {
    switch destination {
    case let .compose(model): CommunityComposerView(model: model)
    case let .edit(model): CommunityEditView(model: model)
    case .post, .activity, .author: EmptyView()
    }
  }
}
