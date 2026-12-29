import CommunityEditorFeature
import CommunityMarkdownFeature
import CommunityService
import Foundation
import FriendlyUIKit
import Models
import SwiftUI
import VideoPlayerFeature

struct CommunityPostDetailView<Author: View>: View {
  private let author: (UserId, UserAccessHash) -> Author
  @Bindable private var model: CommunityPostDetailViewModel
  @Environment(\.scenePhase) private var scenePhase
  @State private var requestedVideo: URL?
  @State private var repliedPostToReveal: Int64?
  @State private var isShowingSheet = false
  @State private var didPosition = false
  @State private var replyBarHeight: CGFloat = 0
  @State private var highlightedReplyID: Int64?
  private let avatarURL: (CommunityPost.Owner.Avatar) -> URL
  private let currentUser: CommunityPost.Owner?
  @State private var focusReplyOnAppear: Bool
  private let initialReplyID: Int64?

  init(
    model: CommunityPostDetailViewModel, currentUser: CommunityPost.Owner?,
    avatarURL: @escaping (CommunityPost.Owner.Avatar) -> URL,
    focusReplyOnAppear: Bool = false,
    initialReplyID: Int64? = nil,
    initialVideo: URL? = nil,
    author: @escaping (UserId, UserAccessHash) -> Author
  ) {
    self.author = author
    _requestedVideo = State(initialValue: initialVideo)
    self.model = model
    self.currentUser = currentUser
    self.avatarURL = avatarURL
    _focusReplyOnAppear = State(initialValue: focusReplyOnAppear)
    self.initialReplyID = initialReplyID
  }

  var body: some View { contentView() }
}

private extension CommunityPostDetailView {
  @ViewBuilder
  private func destinationView(_ destination: CommunityPostDetailViewModel.Destination) -> some View {
    switch destination {
    case let .compose(model): CommunityComposerView(model: model)
    case let .edit(model): CommunityEditView(model: model)
    case .author: EmptyView()
    }
  }

  private func contentView() -> some View {
    discussionView()
      .alert(.postReplyUncertain, isPresented: replyRetryPresented) {
        Button(.postRepliesRetry) { publishReply(confirmedRetry: true) }
        Button(.commonCancel, role: .cancel) {}
      }
      .alert(.postReply, isPresented: Binding(
        get: { model.destination?.composer == nil && replyError != nil && !replyRetryPresented.wrappedValue },
        set: { if !$0 { model.sendError = nil; model.replyComposer?.dismissPublicationError() } }
      )) {
        Button(.commonOk, role: .cancel) { model.sendError = nil; model.replyComposer?.dismissPublicationError() }
      } message: {
        if let error = replyError { Text(error) }
      }
      .alert(model.mutationTitle, isPresented: Binding(
        get: { model.mutationError != nil },
        set: { if !$0 { model.mutationError = nil } }
      )) {
        Button(.commonOk, role: .cancel) { model.mutationError = nil }
      } message: {
        if let error = model.mutationError { Text(error) }
      }
  }

  private func discussionView() -> some View {
    scrollView()
      .background(Constants.background)
      .navigationTitle(.postTitle)
      .navigationBarTitleDisplayMode(.inline)
      .hidesTabBar()
      .safeAreaBar(edge: .bottom) {
        replyBar()
          .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { replyBarHeight = $0 }
      }
      .overlay(alignment: .bottom) {
        if replyBarHeight > 0 {
          replySuggestions().padding(.bottom, replyBarHeight)
        }
      }
      .sheet(item: $model.sheetDestination, onDismiss: sheetDismissed) {
        destinationView($0)
          .onAppear { isShowingSheet = true }
      }
      .navigationDestination(item: $model.navigationDestination) { destination in
        switch destination {
        case let .author(id, accessHash):
          author(id, accessHash)
        case .compose, .edit: EmptyView()
        }
      }
      .task { await model.activate() }
      .task(id: highlightedReplyID) { await clearHighlight() }
      .refreshable { await model.load() }
      .onDisappear { model.stop() }
      .onChange(of: scenePhase) {
        if scenePhase != .active && model.destination?.composer == nil { Task { await model.saveDraft() } }
      }
  }

  private var replyRetryPresented: Binding<Bool> {
    Binding(
      get: { model.destination?.composer == nil && model.replyComposer?.needsRetryConfirmation == true },
      set: { model.replyComposer?.needsRetryConfirmation = $0 })
  }

  private var replyError: LocalizedStringResource? {
    model.sendError ?? model.replyComposer?.publicationError
  }

  private func publishReply(confirmedRetry: Bool = false) {
    guard let composer = model.replyComposer else { return }
    composer.perform { await composer.publish(confirmedRetry: confirmedRetry) }
  }

  private func scrollView() -> some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: Constants.zero) {
          ancestorsView()
          selectedPostView().id(model.post.id)
          repliesView()
        }
      }
      .scrollDismissesKeyboard(.interactively)
      // The previous offset can fall outside the shorter thread after sending.
      .id(model.scrollToReplyID)
      .onChange(of: model.loaded, initial: true) { positionInitially(using: proxy) }
      .onChange(of: model.scrollToReplyID) {
        if !isShowingSheet { revealSentReply() }
      }
      .onChange(of: repliedPostToReveal) {
        guard let id = repliedPostToReveal, id == model.post.id else { return }
        proxy.scrollTo(id, anchor: .bottom)
      }
    }
  }

  private func sheetDismissed() {
    isShowingSheet = false
    revealSentReply()
  }

  private func revealSentReply() {
    guard let id = model.scrollToReplyID, id == model.post.id, id != repliedPostToReveal else {
      return
    }
    didPosition = true
    repliedPostToReveal = id
  }

  private func positionInitially(using proxy: ScrollViewProxy) {
    guard model.loaded, !didPosition, model.scrollToReplyID != model.post.id else { return }
    didPosition = true
    let target = initialReplyID.flatMap { id in
      model.replies.contains(where: { $0.id == id }) ? id : nil
    }
    if let target {
      proxy.scrollTo(target, anchor: .top)
    } else if !model.ancestorRows.isEmpty {
      proxy.scrollTo(model.post.id, anchor: .top)
    }
    highlightedReplyID = target
  }

  @ViewBuilder
  private func ancestorsView() -> some View {
    ForEach(model.ancestorRows) { ancestor in
      ancestorView(ancestor)
    }
  }

  private func ancestorView(_ item: CommunityFeedPost) -> some View {
    postRow(item, showsFooter: false)
      .frame(minHeight: Constants.connectedPostMinimumHeight, alignment: .topLeading)
      .overlay { connectorView() }
  }

  private func selectedPostView() -> some View {
    postLayout(for: model.post, original: selectedContent) { displayed in
      selectedBodyView(displayed)
        .environment(
          \.requestedMarkdownVideo, model.loaded || model.loadError != nil ? $requestedVideo : nil)
    } reply: {
      model.reply(to: model.post)
    }
  }

  @ViewBuilder
  private func repliesView() -> some View {
    CommunitySectionHeader(title: .postRepliesTitle)
    if model.isLoading && !model.loaded { loadingView() }
    if let error = model.loadError { errorView(error) { Task { await model.load() } } }
    if model.loaded && model.replies.isEmpty && model.pendingReplies.isEmpty {
      Text(.postRepliesEmpty).foregroundStyle(.secondary).padding(Constants.padding)
    }
    ForEach(model.replyGroups) { group in
      replyGroupView(group)
      Divider()
    }
    ForEach(model.pendingRows) { reply in
      postRow(reply)
        .id(reply.id)
      Divider()
    }
    paginationView()
  }

  private func replyGroupView(_ group: CommunityDiscussionReply) -> some View {
    ForEach(group.rows) { reply in
      let isLast = reply.id == group.rows.last?.id
      postRow(reply, showsFooter: isLast, showsFullContent: group.rows.count > 1)
        .frame(
          minHeight: isLast ? nil : Constants.connectedPostMinimumHeight, alignment: .topLeading
        )
        .overlay { if !isLast { connectorView() } }
        .background(highlightedReplyID == reply.id ? Constants.highlight : .clear)
        .id(reply.id)
    }
  }

  private func connectorView() -> some View {
    Canvas { context, size in
      let start = CGPoint(x: Constants.connectorCenterX, y: Constants.connectorStartY)
      let end = CGPoint(x: Constants.connectorCenterX, y: size.height)
      guard end.y > start.y else { return }
      var path = Path()
      path.move(to: start)
      path.addLine(to: end)
      context.stroke(path, with: .color(Constants.connectorColor),
                     style: StrokeStyle(lineWidth: Constants.connectorWidth, lineCap: .round))
    }
    .allowsHitTesting(false)
  }

  private func postRow(
    _ item: CommunityFeedPost, showsFooter: Bool = true, showsFullContent: Bool = false
  ) -> some View {
    postLayout(for: item.post, original: item.content, showsFooter: showsFooter) { displayed in
      if showsFullContent {
        selectedBodyView(displayed)
      } else {
        CommunityPostContent(
          content: displayed,
          expandsInPlace: true,
          viewerID: model.accountID,
          openMention: model.openProfile
        ) { video in
          requestedVideo = video
          select(item.post)
        }
      }
    } reply: {
      model.reply(to: item.post)
    }
    .contentShape(.rect)
    .onTapGesture { select(item.post) }
    .accessibilityAction(named: .postReadAll) { select(item.post) }
  }

  private func select(_ post: CommunityPost) {
    guard post.id != model.post.id else { return }
    withAnimation(.easeOut(duration: Constants.selectionDuration)) {
      model.select(post)
    }
    Task {
      if !model.loaded { await model.load() }
    }
    Task { await model.restore() }
  }

  private func clearHighlight() async {
    guard highlightedReplyID != nil else { return }
    do { try await Task.sleep(for: .seconds(Constants.highlightDuration)) } catch { return }
    highlightedReplyID = nil
  }

  private func postLayout<Content: View>(
    for post: CommunityPost, original: CommunityFeedPost.Content, showsFooter: Bool = true,
    @ViewBuilder content: @escaping (CommunityFeedPost.Content) -> Content,
    reply: @escaping () -> Void
  ) -> some View {
    VStack(alignment: .leading, spacing: Constants.zero) {
      CommunitySharedByView(
        post: post,
        viewerID: model.accountID,
        avatarURL: avatarURL,
        openProfile: model.openProfile
      )
      HStack(alignment: .top, spacing: Constants.avatarSpacing) {
        authorAvatar(for: post)
        CommunityPostTranslationView(
          original: original, allowsTranslation: model.canTranslate(post)
        ) { displayed, translation in
          VStack(alignment: .leading, spacing: Constants.postSpacing) {
            headerView(for: post, translation: translation)
            content(displayed)
              .environment(\.selectsMarkdownText, true)
              .textSelection(.enabled)
            if showsFooter { footerView(post, reply: reply) }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .padding(.horizontal, Constants.padding)
    .padding(.top, Constants.postTopPadding)
    .padding(.bottom, Constants.postBottomPadding)
  }

  private func footerView(_ post: CommunityPost, reply: @escaping () -> Void) -> some View {
    let showsRepost = model.canShare && post.descriptor == model.post.descriptor
    return HStack(spacing: Constants.spacing) {
      CommunityPostFooter(
        post: post,
        avatarURL: avatarURL,
        alignment: .leading,
        showsReplySymbol: showsRepost,
        reply: reply
      )
      if showsRepost { repostButton().layoutPriority(1) }
    }
  }

  private func repostButton() -> some View {
    let title: LocalizedStringResource = model.isShared ? .postUnshare : .postShare
    return Button {
      Task { await model.toggleShare() }
    } label: {
      ViewThatFits(in: .horizontal) {
        Label(title, systemImage: Constants.shareIcon).fixedSize()
        Image(systemName: Constants.shareIcon)
      }
      .font(.subheadline.weight(.medium))
      .foregroundStyle(model.isShared ? Color.accentColor : Color.secondary)
      .frame(minWidth: Constants.controlHeight, minHeight: Constants.controlHeight)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .disabled(model.isSharing || model.replyComposer?.isPublishing == true)
    .accessibilityLabel(Text(title))
    .accessibilityIdentifier("community.share")
  }

  @ViewBuilder
  private func authorAvatar(for post: CommunityPost) -> some View {
    if let owner = post.owner {
      Button { model.openProfile(owner) } label: {
        CommunityAvatar(owner: owner, avatarURL: avatarURL)
          .frame(width: Constants.avatarSize, height: Constants.avatarSize)
          .contentShape(.circle)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text(.postProfile(owner.nickname)))
      .accessibilityHint(.postAuthorHint)
    } else {
      CommunityAvatar(owner: post.owner, avatarURL: avatarURL)
        .frame(width: Constants.avatarSize, height: Constants.avatarSize)
    }
  }

  private func headerView(
    for post: CommunityPost, translation: CommunityPostTranslationViewModel?
  ) -> some View {
    CommunityPostHeader(
      post: post, openProfile: model.openProfile, canManage: model.canManage(post),
      isDeleting: model.deletingID == post.id, actionsDisabled: model.deletingID != nil,
      edit: { model.edit(post) }, delete: { Task { await model.delete(post) } },
      translation: translation)
  }

  @ViewBuilder
  private func selectedBodyView(_ content: CommunityFeedPost.Content) -> some View {
    if let source = content.source {
      if let document = content.document {
        MarkdownPreview(
          document: document,
          allowsImageViewing: true,
          highlightsMention: { content.highlightsMention($0, viewerID: model.accountID) },
          onMentionTapped: { id in
            if let user = content.mentionedUser(entityID: id) { model.openProfile(user) }
          }
        )
      } else {
        MarkdownPreview(source: source, allowsImageViewing: true)
      }
    } else {
      Label(.postDeleted, systemImage: Constants.delete).foregroundStyle(.secondary)
    }
  }

  private var selectedContent: CommunityFeedPost.Content {
    if let content = model.selectedRow?.content, content.source == model.post.text { return content }
    return .init(source: model.post.text, document: nil)
  }

  @ViewBuilder
  private func paginationView() -> some View {
    if model.isLoadingMore { loadingView() }
    if let error = model.pageError { errorView(error) { Task { await model.loadMore() } } }
    if model.nextID != nil && !model.isLoadingMore && model.pageError == nil {
      Button(.feedLoadMore) { Task { await model.loadMore() } }
        .frame(maxWidth: .infinity).padding(Constants.padding)
    }
  }

  private func loadingView() -> some View {
    ProgressView().frame(maxWidth: .infinity).padding(Constants.padding)
  }

  private func errorView(_ message: LocalizedStringResource, retry: @escaping () -> Void) -> some View {
    VStack(spacing: Constants.spacing) {
      Text(message).foregroundStyle(.secondary)
      Button(.postRepliesRetry, action: retry)
    }
    .frame(maxWidth: .infinity).padding(Constants.padding)
  }

  @ViewBuilder
  private func replySuggestions() -> some View {
    if let composer = model.replyComposer, model.destination == nil, composer.isReady,
       !composer.isPublishing, !composer.isPerformingAction {
      MentionSuggestionsView(editor: composer.editor)
    }
  }

  private func replyBar() -> some View {
    HStack(alignment: .top, spacing: Constants.spacing) {
      CommunityAvatar(owner: currentUser, avatarURL: avatarURL)
        .frame(width: Constants.barAvatarSize, height: Constants.barAvatarSize)
        .frame(width: Constants.controlHeight, height: Constants.controlHeight)
      replyControls()
    }
    .padding(Constants.barPadding)
    .glassEffect(in: .rect(cornerRadius: Constants.barCornerRadius))
    .padding(.horizontal, Constants.padding)
    .padding(.vertical, Constants.barPadding)
  }

  @ViewBuilder
  private func replyControls() -> some View {
    if let composer = model.replyComposer {
      HStack(alignment: .bottom, spacing: Constants.replyControlSpacing) {
        inputView(composer)
        expandButton()
        if !composer.editor.markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          sendButton(composer)
        }
      }
      .disabled(!composer.isReady || composer.isPublishing || composer.isPerformingAction)
    }
  }

  @ViewBuilder
  private func inputView(_ composer: CommunityComposerViewModel) -> some View {
    if !composer.isReady {
      ProgressView().frame(maxWidth: .infinity, minHeight: Constants.controlHeight)
    } else if model.destination?.composer === composer {
      Text(verbatim: composer.editor.plainText)
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: Constants.controlHeight, alignment: .leading)
    } else if composer.plainText != nil || composer.editor.isMentionReply {
      CommunityReplyField(
        editor: composer.editor,
        placeholder: .postReplyPlaceholder,
        autofocus: focusReplyOnAppear
      )
      .onAppear { focusReplyOnAppear = false }
      .id(composer.id)
      .frame(maxWidth: .infinity, minHeight: Constants.controlHeight, alignment: .leading)
    } else {
      Button(.postReplyMarkdownDraft) { model.expandEditor() }
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: Constants.controlHeight, alignment: .leading)
    }
  }

  private func expandButton() -> some View {
    Button(.postReplyExpand, systemImage: Constants.expand) { model.expandEditor() }
      .labelStyle(.iconOnly)
      .foregroundStyle(.primary)
      .frame(width: Constants.controlHeight, height: Constants.controlHeight)
      .buttonStyle(.plain)
  }

  private func sendButton(_ composer: CommunityComposerViewModel) -> some View {
    Button { publishReply() } label: {
      if composer.isPublishing { ProgressView() } else { Image(systemName: Constants.send) }
    }
    .accessibilityLabel(.composerPublish)
    .buttonStyle(.glassProminent)
    .buttonBorderShape(.circle)
    .frame(width: Constants.controlHeight, height: Constants.controlHeight)
    .disabled(!composer.canPublish)
  }

}

private enum Constants {
  static let shareIcon = "arrow.2.squarepath"
  static let zero: CGFloat = 0
  static let spacing: CGFloat = 10
  static let postSpacing: CGFloat = 4
  static let postTopPadding: CGFloat = 12
  static let postBottomPadding: CGFloat = 8
  static let avatarSpacing: CGFloat = 10
  static let avatarSize: CGFloat = 40
  static let barAvatarSize: CGFloat = 40
  static let controlHeight: CGFloat = 44
  static let barCornerRadius: CGFloat = 30
  static let replyControlSpacing: CGFloat = 8
  static let padding: CGFloat = 16
  static let barPadding: CGFloat = 8
  static let connectorWidth: CGFloat = 2
  static let connectorGap: CGFloat = postTopPadding
  static let connectorCenterX: CGFloat = padding + avatarSize / 2
  static let connectorStartY: CGFloat = postTopPadding + avatarSize + connectorGap
  static let connectorMinimumLength: CGFloat = 16
  static let connectedPostMinimumHeight = connectorStartY + connectorMinimumLength
  static let connectorColor = Color(uiColor: .separator)
  static let background = Color(uiColor: .systemBackground)
  static let delete = "trash"
  static let expand = "arrow.up.left.and.arrow.down.right"
  static let send = "arrow.up"
  static let selectionDuration = 0.22
  static let highlightDuration = 2.5
  static let highlight = Color.accentColor.opacity(0.12)
}
