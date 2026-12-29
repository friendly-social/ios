import CommunityService
import FriendlyUIKit
import SwiftUI

public struct MentionSuggestionsView: View {
  static let maximumHeight: CGFloat = 184

  @ScaledMetric(relativeTo: .body) private var lineHeight = Constants.bodyHeight
  private let model: MentionSuggestionsModel
  private let query: String?
  private let select: (CommunityPost.Owner) -> Void

  public init(editor: CommunityEditorViewModel) {
    self.init(
      model: editor.suggestions,
      query: editor.focusedMentionQuery?.value,
      select: editor.selectMention
    )
  }

  init(
    model: MentionSuggestionsModel,
    query: String?,
    select: @escaping (CommunityPost.Owner) -> Void
  ) {
    self.model = model
    self.query = query
    self.select = select
  }

  public var body: some View {
    if let query {
      let shape = RoundedRectangle(cornerRadius: Constants.cornerRadius)
      content(for: query)
        .clipShape(shape)
        .glassEffect(.regular, in: shape)
        .padding(.horizontal, Constants.inset)
        .task { await model.load() }
    }
  }
}

private extension MentionSuggestionsView {
  @ViewBuilder
  private func content(for query: String) -> some View {
    switch model.matches(query) {
    case .loading:
      ProgressView().frame(maxWidth: .infinity).padding(Constants.inset)
    case .failed:
      Button(.mentionRetry) { Task { await model.load() } }
        .frame(maxWidth: .infinity)
        .padding(Constants.inset)
    case let .results(users) where users.isEmpty:
      Text(.mentionEmpty)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Constants.inset)
    case let .results(users):
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(users, id: \.id) { user in row(user) }
        }
      }
      .scrollBounceBehavior(.basedOnSize)
      .scrollDismissesKeyboard(.never)
      .frame(maxHeight: listHeight(count: users.count))
      .clipped()
    }
  }

  private func listHeight(count: Int) -> CGFloat {
    let rowHeight = max(Constants.avatarSize, lineHeight) + 2 * Constants.rowInset
    return min(Self.maximumHeight, CGFloat(count) * rowHeight)
  }

  private func row(_ user: CommunityPost.Owner) -> some View {
    Button { select(user) } label: {
      HStack(spacing: Constants.spacing) {
        AvatarView(url: model.avatarURL(for: user), size: Constants.avatarSize)
          .accessibilityHidden(true)
        Text(verbatim: user.nickname)
          .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(.horizontal, Constants.spacing)
      .padding(.vertical, Constants.rowInset)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

private enum Constants {
  static let bodyHeight: CGFloat = 22
  static let avatarSize: CGFloat = 32
  static let cornerRadius: CGFloat = 24
  static let inset: CGFloat = 16
  static let rowInset: CGFloat = 8
  static let spacing: CGFloat = 12
}
