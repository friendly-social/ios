import CommunityMarkdownFeature
import CommunityPostListFeature
import CommunityService
import Foundation
import FriendlyUIKit
import Models
import SwiftUI

public struct CommunityView<ActivityDestination: View, Author: View, Header: View>: View {
  @Environment(\.scenePhase) private var scenePhase
  @Bindable private var model: CommunityViewModel
  @State private var imageLayoutCache = MarkdownImageLayoutCache()
  private let author: (UserId, UserAccessHash) -> Author
  private let avatarURL: (CommunityPost.Owner.Avatar) -> URL
  private let profileHeader: Header?
  private let activityDestination: () -> ActivityDestination

  public init(
    model: CommunityViewModel,
    author: @escaping (UserId, UserAccessHash) -> Author,
    @ViewBuilder activityDestination: @escaping () -> ActivityDestination
  ) where Header == EmptyView {
    self.model = model
    self.avatarURL = model.avatarURL
    self.author = author
    self.profileHeader = nil
    self.activityDestination = activityDestination
  }

  public init(
    model: CommunityViewModel,
    author: @escaping (UserId, UserAccessHash) -> Author,
    @ViewBuilder profileHeader: () -> Header
  ) where ActivityDestination == EmptyView {
    self.model = model
    self.avatarURL = model.avatarURL
    self.author = author
    self.profileHeader = profileHeader()
    self.activityDestination = { EmptyView() }
  }

  public var body: some View {
    contentView()
  }
}

private extension CommunityView {

  private func contentView() -> some View {
    listContent()
      .navigationDestination(item: $model.navigationDestination) { destination in
        switch destination {
        case let .post(route): postDetails(for: route)
        case .activity: activityDestination().hidesTabBar()
        case let .author(id, accessHash):
          author(id, accessHash)
        case .compose, .edit: EmptyView()
        }
      }
      .alert(
        .postMutationUnconfirmed,
        isPresented: Binding(
          get: { model.mutationError != nil }, set: { if !$0 { model.mutationError = nil } })
      ) {
        Button(.commonOk, role: .cancel) { model.mutationError = nil }
      } message: {
        if let error = model.mutationError { Text(error) }
      }
      .markdownImageLayoutCache(imageLayoutCache)
  }

  @ViewBuilder
  private func listContent() -> some View {
    if let profileHeader {
      let items = model.feedPosts
      CommunityPostList(items) {
        profileHeader
        if !items.isEmpty {
          CommunitySectionHeader(title: .profilePostListTitle, style: .profile)
        }
      } row: { postCard($0) } footer: { profilePagination() }
      .communityPostSheet(model)
      .onDisappear { model.stop() }
    } else {
      feedNavigationContent()
    }
  }

  @ViewBuilder
  private func profilePagination() -> some View {
    if let error = model.error {
      VStack {
        Text(error)
        Button(.postRepliesRetry) { Task { await model.retryPage() } }
      }
      .padding(Constants.padding)
    } else if model.isLoading {
      ProgressView().frame(maxWidth: .infinity).padding(Constants.padding)
    } else if let cursor = model.nextID {
      ProgressView()
        .frame(maxWidth: .infinity)
        .padding(Constants.padding)
        .onAppear { model.loadMoreButtonTapped() }
        .id(cursor)
    }
  }

  private func feedNavigationContent() -> some View {
    CommunityPostList(model.feedPosts, header: feedHeader, row: postCard, footer: feedPagination)
      .transaction { $0.animation = nil }
      .background(Constants.background)
      .navigationTitle(Text(verbatim: "Friendly"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { activityToolbar() }
      .refreshable {
        await model.load()
        await model.refreshActivity()
      }
      .task(id: scenePhase == .active && model.navigationDestination == nil) {
        if scenePhase == .active && model.navigationDestination == nil { await model.refreshActivity() }
      }
      .task { await model.load() }
      .task { await model.loadProfile() }
      .task { await model.observeDraft() }
      .onDisappear {
        model.stop()
      }
  }

  private func postDetails(for route: CommunityViewModel.PostDetailRoute) -> some View {
    CommunityPostDetailView(
      model: route.model,
      currentUser: model.currentUser, avatarURL: avatarURL,
      focusReplyOnAppear: route.focusReplyOnAppear, initialVideo: route.video, author: author)
  }

  private func activityToolbar() -> some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) {
      Button(.communityActivity, systemImage: Constants.activity) {
        model.openActivity()
      }
      .labelStyle(.iconOnly)
      .badge(model.hasNewActivity ? Text(verbatim: "") : nil)
      .accessibilityLabel(Text(model.hasNewActivity ? .communityActivityNew : .communityActivity))
    }
  }

  private func postCard(_ item: CommunityFeedPost) -> some View {
    let post = model.displayedPost(item.post)
    return CommunityPostCard(
      post: post,
      content: item.content,
      viewerID: model.accountID,
      avatarURL: avatarURL,
      openProfile: model.openProfile,
      canManage: model.showsPostActions(for: post), canTranslate: model.canTranslate(post),
      isDeleting: model.deletingID == post.id,
      actionsDisabled: model.deletingID != nil,
      edit: { model.editButtonTapped(post) },
      delete: { model.deleteButtonTapped(post) },
      reply: { model.openDetails(item, focusReply: true) },
      openDetails: { model.openDetails(item, video: $0) }
    )
  }

  @ViewBuilder
  private func feedHeader() -> some View {
    CommunityComposePrompt(
      owner: model.currentUser, draftState: model.draftState,
      avatarURL: avatarURL, compose: model.compose)
      .disabled(model.deletingID != nil)
    Divider()
    if let notice = model.notice {
      Text(notice).font(.callout).foregroundStyle(Constants.secondary).padding(Constants.padding)
    }
    if let error = model.error {
      Text(error).foregroundStyle(Constants.error).padding(Constants.padding)
    }
    emptyView()
  }

  @ViewBuilder
  private func feedPagination() -> some View {
    if model.isLoading {
      ProgressView().frame(maxWidth: .infinity).padding(Constants.padding)
    } else if model.nextID != nil {
      Button(.feedLoadMore) {
        model.loadMoreButtonTapped()
      }
      .frame(maxWidth: .infinity)
      .padding(Constants.padding)
    }
  }

  @ViewBuilder
  private func emptyView() -> some View {
    if model.feedPosts.isEmpty && !model.isLoading && model.error == nil {
      ContentUnavailableView(
        .feedEmpty,
        systemImage: Constants.empty,
        description: Text(.feedEmptyHint))
    }
  }
}

private enum Constants {
  static let padding: CGFloat = 16
  static let secondary = Color.secondary
  static let error = Color.red
  static let background = Color(uiColor: .systemBackground)
  static let empty = "text.bubble"
  static let activity = "bell"
}
