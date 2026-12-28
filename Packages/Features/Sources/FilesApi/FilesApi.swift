import DependenciesMacros
import Foundation
import Models

@DependencyClient
public struct FilesApi: Sendable {
  public var upload: @Sendable (Data) async throws -> FileDescriptor
  public var uploadAuthorized: @Sendable (Data, UploadCredentials) async throws -> FileDescriptor
  public var uploadMedia: @Sendable (
    _ file: Media,
    _ credentials: UploadCredentials
  ) async throws -> FileDescriptor
  public var downloadURL: @Sendable (DownloadRequest) -> URL = { _ in URL(fileURLWithPath: "/") }

  public enum Error: Swift.Error {
    case ioError(Swift.Error)
    case serverError(statusCode: Int)
  }
}

extension FilesApi {
  public struct Media: Sendable {
    public enum Format: String, Sendable { case mp4, m4a, mp3, wav, aac, caf, aiff, flac }
    public let data: Data
    public let format: Format
    public let progress: @Sendable (Double) -> Void

    public init(data: Data, format: Format, progress: @escaping @Sendable (Double) -> Void) {
      self.data = data
      self.format = format
      self.progress = progress
    }
  }

  public struct UploadCredentials: Sendable, Equatable {
    public let accountID: Int64
    public let token: String

    public init(accountID: Int64, token: String) {
      self.accountID = accountID
      self.token = token
    }
  }

  public struct DownloadRequest: Sendable {
    public let id: Int64
    public let accessHash: String

    public init(id: Int64, accessHash: String) {
      self.id = id
      self.accessHash = accessHash
    }
  }
}

extension FilesApi {
  public func downloadURL(for descriptor: FileDescriptor) -> URL {
    downloadURL(.init(id: descriptor.id.int64, accessHash: descriptor.accessHash.string))
  }
}
