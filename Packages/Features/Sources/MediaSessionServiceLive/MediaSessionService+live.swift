import Dependencies
import MediaSessionService

extension MediaSessionService: DependencyKey {
  package static let liveValue: Self = {
    let live = MediaSessionServiceLive()
    return Self(
      activate: { try live.activate($0, kind: $1) },
      release: { live.release($0) }
    )
  }()
}
