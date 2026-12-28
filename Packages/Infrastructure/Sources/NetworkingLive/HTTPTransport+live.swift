import Dependencies
import Networking

extension HTTPTransport {
  public static func live() -> Self {
    let live = HTTPTransportLive()
    return .init(
      data: live.data,
      uploadWithProgress: { try await live.upload($0, from: $1, progress: $2) },
      upload: { try await live.upload($0, from: $1) }
    )
  }
}

extension HTTPTransport: DependencyKey {
  public static var liveValue: Self { .live() }
}
