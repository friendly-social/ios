import Dependencies
import ProfileFormService

private extension ProfileFormService {
  private static func live() -> Self {
    let live = ProfileFormServiceLive()
    return .init(
      importAvatar: { try await live.importAvatar($0) },
      signUp: { try await live.signUp($0) },
      updateProfile: { try await live.updateProfile($0) },
      unlinkEmail: { try await live.unlinkEmail() }
    )
  }
}

extension ProfileFormService: DependencyKey {
  public static var liveValue: Self { .live() }
}
