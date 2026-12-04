import CommunityMarkdownService
import CommunityService

struct CommunityFeedPost: Identifiable, Sendable {
  let post: CommunityPost
  let content: Content
  var id: Int64 { post.id }

  final class Content: Sendable {
    let source: String?
    let rich: CommunityRichText?
    let document: MarkdownDocument?

    var excerpt: MarkdownExcerpt? {
      document.map(MarkdownExcerpt.init)
    }

    func highlightsMention(_ entityID: String, viewerID: Int64?) -> Bool {
      guard let viewerID, case let .mention(owner)? = rich?.entities[entityID] else { return false }
      return owner.id == viewerID
    }

    init(source: String?, document: MarkdownDocument?, rich: CommunityRichText? = nil) {
      self.source = source
      self.rich = rich
      self.document = document
    }
  }
}
