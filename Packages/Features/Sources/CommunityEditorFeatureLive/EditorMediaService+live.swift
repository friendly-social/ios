import CommunityEditorFeature
import Dependencies

extension EditorMediaService: DependencyKey {
  public static let liveValue: Self = {
    let live = EditorMediaServiceLive()
    return .init(
      stage: { try await live.stage($0, session: $1) },
      upload: { try await live.upload($0, session: $1, progress: $2) }
    )
  }()
}
