import CommunityService

package struct CommunityRichTextResponse: Decodable {
  private let markdown: String
  private let entities: [String: Entity]

  package var rich: CommunityRichText {
    .init(markdown: markdown, entities: entities.mapValues { .mention($0.user) })
  }

  private struct Entity: Decodable {
    enum Kind: String, Decodable { case mention }
    let type: Kind
    let user: CommunityPost.Owner
  }
}
