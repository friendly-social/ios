import CommunityService

package struct CommunityRichTextPayload: Encodable {
  private struct Entity: Encodable {
    let type = "mention"
    let userId: Int64
  }

  private let markdown: String
  private let entities: [String: Entity]

  package init(_ rich: CommunityRichText) {
    markdown = rich.markdown
    entities = rich.entities.mapValues { Entity(userId: $0.mentionedUser.id) }
  }
}
