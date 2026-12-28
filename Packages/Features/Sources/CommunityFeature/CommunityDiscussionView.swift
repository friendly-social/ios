import CommunityMarkdownFeature
import CommunityService
import Models
import SwiftUI

@MainActor
public struct CommunityDiscussionView<Author: View>: View {
  private let author: (UserId, UserAccessHash) -> Author
  @State private var model: CommunityPostDetailViewModel
  @State private var imageLayoutCache = MarkdownImageLayoutCache()
  private let highlightedReplyID: Int64?

  public init(
    details: CommunityPostDetails, highlightedReplyID: Int64? = nil,
    onUnauthorized: @escaping () -> Void,
    author: @escaping (UserId, UserAccessHash) -> Author
  ) {
    self.author = author
    _model = State(initialValue: CommunityPostDetailViewModel(
      post: details.post, initialDetails: details,
      focusedReply: details.replies.data.compactMap(\.directPost)
        .first(where: { $0.id == highlightedReplyID })?.descriptor,
      onUnauthorized: onUnauthorized))
    self.highlightedReplyID = highlightedReplyID
  }

  public var body: some View { contentView() }
}

private extension CommunityDiscussionView {
  private func contentView() -> some View {
    CommunityPostDetailView(
      model: model, currentUser: model.currentOwner, avatarURL: model.avatarURL,
      initialReplyID: highlightedReplyID, author: author)
      .markdownImageLayoutCache(imageLayoutCache)
  }
}
