import Dependencies
import FilesApi

extension FilesApi {
  public static func live() -> Self {
    let live = FilesApiLive()
    return .init(
      upload: { try await live.upload($0) },
      uploadAuthorized: { try await live.upload($0, credentials: $1) },
      uploadMedia: { file, credentials in
        try await live.upload(
          file.data, credentials: credentials, format: file.format,
          progress: .init(report: file.progress))
      },
      downloadURL: { live.downloadURL(for: $0) })
  }
}

extension FilesApi: DependencyKey {
  public static var liveValue: Self { .live() }
}
