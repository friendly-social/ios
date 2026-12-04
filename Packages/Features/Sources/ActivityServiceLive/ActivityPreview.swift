import ActivityService
import CommunityMarkdownService
import CommunityService

enum ActivityPreview {
  static func parts(_ rich: CommunityRichText?, accountID: Int64) -> [ActivityEvent.PreviewPart] {
    guard let rich else { return [] }
    let mentions = rich.entities.mapValues { entity in
      switch entity { case let .mention(owner): owner.nickname }
    }
    guard let document = try? MarkdownDocument(source: rich.markdown, mentions: mentions) else {
      return [.init(text: String(rich.markdown.prefix(ActivityPreviewBuilder.limit)))]
    }
    var builder = ActivityPreviewBuilder()
    document.visitPlainText { text, mentionID in
      builder.append(text, style: style(for: mentionID, in: rich, accountID: accountID))
      return !builder.isFull
    }
    return builder.parts
  }
}

private extension ActivityPreview {
  private static func style(
    for entityID: String?, in rich: CommunityRichText, accountID: Int64
  ) -> ActivityEvent.PreviewPart.Style {
    guard let entityID, case let .mention(owner)? = rich.entities[entityID] else { return .plain }
    return owner.id == accountID ? .currentUserMention : .mention
  }
}
