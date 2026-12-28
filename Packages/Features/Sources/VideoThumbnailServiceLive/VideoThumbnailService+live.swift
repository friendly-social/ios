import Dependencies
import VideoThumbnailService

extension VideoThumbnailService: DependencyKey {
  public static let liveValue: Self = {
    let service = VideoThumbnailServiceLive()
    return Self(
      cachedThumbnail: { service.cachedThumbnail($0) },
      cachedAspectRatio: { service.cachedAspectRatio($0) },
      thumbnail: { await service.thumbnail($0) }
    )
  }()
}
