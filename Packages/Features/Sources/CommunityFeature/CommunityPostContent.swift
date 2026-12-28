import CommunityMarkdownFeature
import CommunityMarkdownService
import CommunityService
import Foundation
import SwiftUI
import VideoPlayerFeature

struct CommunityPostContent: View {
  let content: CommunityFeedPost.Content
  let expandsInPlace: Bool
  let viewerID: Int64?
  let openMention: ((CommunityPost.Owner) -> Void)?
  let openDetails: (URL?) -> Void
  @State private var isExpanded = false

  var body: some View {
    contentView()
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private extension CommunityPostContent {
  @ViewBuilder
  private func contentView() -> some View {
    if let text = content.source {
      excerptView(for: text)
    } else {
      deletedView()
    }
  }

  @ViewBuilder
  private func excerptView(for source: String) -> some View {
    if isExpanded, let document = content.document {
      markdownPreview(document)
    } else if let excerpt = content.excerpt {
      VStack(alignment: .leading, spacing: Constants.spacing) {
        markdownPreview(excerpt.document)
        if excerpt.isTruncated { readMoreButton() }
      }
    } else {
      Text(verbatim: source)
    }
  }

  private func markdownPreview(_ document: MarkdownDocument) -> some View {
    MarkdownPreview(
      document: document,
      allowsImageViewing: true,
      photoDocument: content.document,
      highlightsMention: { content.highlightsMention($0, viewerID: viewerID) },
      onMentionTapped: openMention.map { open in
        { id in
          if let user = content.mentionedUser(entityID: id) { open(user) }
        }
      }
    )
    .environment(\.openMarkdownVideoPost) { openDetails($0) }
  }

  @ViewBuilder
  private func readMoreButton() -> some View {
    if expandsInPlace {
      readMoreAction()
        .highPriorityGesture(TapGesture().onEnded { isExpanded = true })
    } else {
      readMoreAction()
    }
  }

  private func readMoreAction() -> some View {
    Button(.postReadAll) {
      if expandsInPlace { isExpanded = true } else { openDetails(nil) }
    }
      .font(.subheadline)
      .foregroundStyle(Constants.secondary)
      .frame(minHeight: Constants.touchTarget, alignment: .leading)
      .contentShape(.rect)
      .buttonStyle(.plain)
  }

  private func deletedView() -> some View {
    Label(.postDeleted, systemImage: Constants.delete)
      .foregroundStyle(Constants.secondary)
  }

}

private enum Constants {
  static let spacing: CGFloat = 0
  static let touchTarget: CGFloat = 44
  static let secondary = Color.secondary
  static let delete = "trash"
}
