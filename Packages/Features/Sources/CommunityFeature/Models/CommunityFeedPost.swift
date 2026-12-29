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

    func mentionedUser(entityID: String) -> CommunityPost.Owner? {
      guard case let .mention(user)? = rich?.entities[entityID] else { return nil }
      return user
    }

    func highlightsMention(_ entityID: String, viewerID: Int64?) -> Bool {
      rich?.entities.highlightsMention(entityID, viewerID: viewerID) == true
    }

    init(source: String?, document: MarkdownDocument?, rich: CommunityRichText? = nil) {
      self.source = source
      self.rich = rich
      self.document = document
    }
  }
}
