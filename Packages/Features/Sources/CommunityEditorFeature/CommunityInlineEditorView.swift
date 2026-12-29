import CommunityMarkdownFeature
import SwiftUI

public struct CommunityInlineEditorView: View {
  private let model: CommunityEditorViewModel
  private let placeholder: LocalizedStringResource
  private let isExpanded: Bool
  @ScaledMetric(relativeTo: .body) private var maximumHeight = Constants.maximumHeight

  public init(
    model: CommunityEditorViewModel,
    placeholder: LocalizedStringResource,
    isExpanded: Bool
  ) {
    self.model = model
    self.placeholder = placeholder
    self.isExpanded = isExpanded
  }

  public var body: some View {
    if model.canEditInline {
      inputView().accessibilityHidden(isExpanded)
    } else if let document = model.inlinePreview {
      MarkdownPreview(document: document)
        .frame(maxHeight: maximumHeight, alignment: .topLeading)
        .clipped()
    }
  }
}

private extension CommunityInlineEditorView {
  private func inputView() -> some View {
    PhotoTextView(
      model: model,
      autofocus: false,
      maximumHeight: maximumHeight,
      isActive: !isExpanded
    )
    .overlay(alignment: .topLeading) {
      if model.markdown.isEmpty {
        Text(placeholder)
          .foregroundStyle(.secondary)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
  }
}

private enum Constants {
  static let maximumHeight: CGFloat = 104
}
