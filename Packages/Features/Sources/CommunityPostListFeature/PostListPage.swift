import CommunityService

package enum PostListPage {
  package static func visiblePosts(
    in candidates: [CommunityPost], page: [CommunityPost]
  ) -> [CommunityPost] {
    let deletedIDs = Set(
      page.compactMap { post -> Int64? in
        if case .deleted = post { return post.id }
        return nil
      })
    var seen: Set<Int64> = []
    return candidates.filter {
      if case .deleted = $0 { return false }
      return !deletedIDs.contains($0.id) && seen.insert($0.id).inserted
    }
  }
}
