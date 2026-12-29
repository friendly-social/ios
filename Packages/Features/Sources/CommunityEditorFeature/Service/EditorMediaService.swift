import CommunityProfileService
import Dependencies
import DependenciesMacros
import Foundation
import PhotosUI
import SwiftUI

@DependencyClient
public struct EditorMediaService: Sendable {
  public var stage: @Sendable (
    _ input: EditorMediaInput,
    _ session: CommunitySession
  ) async throws -> EditorMediaFile

  public var upload: @Sendable (
    _ file: EditorMediaFile,
    _ session: CommunitySession,
    _ progress: @escaping @Sendable (EditorMediaProgress) -> Void
  ) async throws -> EditorUploadedMedia
}

public struct EditorUploadedMedia: Equatable, Sendable {
  public let url: URL
  public let poster: URL?
  public let size: CGSize?

  public init(url: URL, poster: URL? = nil, size: CGSize? = nil) {
    self.url = url
    self.poster = poster
    self.size = size
  }
}

public enum EditorMediaInput: Sendable {
  case library(PhotosPickerItem)
  case file(URL)
}

public struct EditorMediaFile: Sendable, Hashable {
  public enum Kind: String, Sendable, Codable { case video, audio }
  public let id: UUID
  public let kind: Kind

  public init(id: UUID, kind: Kind) {
    self.id = id
    self.kind = kind
  }
}

public enum EditorMediaProgress: Sendable {
  case preview(Data?, String)
  case compressing(Double)
  case uploading(Double)
}

public enum EditorMediaError: Error {
  case unsupported
  case tooLarge
  case missing
}

extension EditorMediaService: TestDependencyKey {
  public static let testValue = Self()
}
