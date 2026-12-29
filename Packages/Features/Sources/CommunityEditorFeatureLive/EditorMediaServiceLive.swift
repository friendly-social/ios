import AVFoundation
import CommunityEditorFeature
import CommunityProfileService
import CoreTransferable
import CryptoKit
import Dependencies
import FilesApi
import Foundation
import ImageService
import MediaFileService
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

actor EditorMediaServiceLive {
  @Dependency(CommunityProfileService.self) private var profile
  @Dependency(FilesApi.self) private var files
  @Dependency(ImageService.self) private var images
  @Dependency(MediaFileService.self) private var cache
  private let directory: URL
  private struct Transfer {
    let task: Task<EditorUploadedMedia, Error>
    var subscribers: Set<UUID>
  }
  private var tasks: [URL: Transfer] = [:]

  init(directory: URL = URL.applicationSupportDirectory.appending(path: "EditorMedia")) {
    self.directory = directory
  }

  func stage(_ input: EditorMediaInput, session: CommunitySession) async throws -> EditorMediaFile {
    try check(session)
    switch input {
    case let .library(item):
      guard let movie = try await item.loadTransferable(type: MovieFile.self) else {
        throw EditorMediaError.unsupported
      }
      defer { try? FileManager.default.removeItem(at: movie.url) }
      return try await store(movie.url, kind: .video, session: session)
    case let .file(url):
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      guard let type = UTType(filenameExtension: url.pathExtension) else {
        throw EditorMediaError.unsupported
      }
      if type.conforms(to: .movie) { return try await store(url, kind: .video, session: session) }
      guard type.conforms(to: .audio) else { throw EditorMediaError.unsupported }
      return try await store(url, kind: .audio, session: session)
    }
  }

  func upload(
    _ file: EditorMediaFile, session: CommunitySession,
    progress: @escaping @Sendable (EditorMediaProgress) -> Void
  ) async throws -> EditorUploadedMedia {
    try check(session)
    let folder = location(file, session: session)
    let id = UUID()
    let task: Task<EditorUploadedMedia, Error>
    if let current = tasks[folder], !current.task.isCancelled {
      task = current.task
      tasks[folder]?.subscribers.insert(id)
    } else {
      let previous = tasks[folder]?.task
      task = Task {
        _ = await previous?.result
        try check(session)
        return try await send(file, folder: folder, session: session, progress: progress)
      }
      tasks[folder] = Transfer(task: task, subscribers: [id])
    }
    defer { release(id, folder: folder) }
    return try await withTaskCancellationHandler {
      try await task.value
    } onCancel: {
      Task { await self.release(id, folder: folder) }
    }
  }
}

private extension EditorMediaServiceLive {
  private struct Metadata: Codable {
    let kind: EditorMediaFile.Kind
    let name: String
    let source: String
    var remote: URL?
    var poster: URL?
    var size: CGSize?

    var uploaded: EditorUploadedMedia? {
      remote.map { EditorUploadedMedia(url: $0, poster: poster, size: size) }
    }
  }

  private struct MovieFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
      FileRepresentation(importedContentType: .movie) { item in
        let target = URL.temporaryDirectory.appending(path: UUID().uuidString)
          .appendingPathExtension(item.file.pathExtension)
        try FileManager.default.copyItem(at: item.file, to: target)
        return Self(url: target)
      }
    }
  }

  private func release(_ id: UUID, folder: URL) {
    guard tasks[folder]?.subscribers.remove(id) != nil,
      let current = tasks[folder], current.subscribers.isEmpty else { return }
    current.task.cancel()
    Task {
      _ = await current.task.result
      if tasks[folder]?.task == current.task { tasks[folder] = nil }
    }
  }

  private func check(_ session: CommunitySession) throws {
    try Task.checkCancellation()
    guard profile.isCurrentSession(session) else { throw CancellationError() }
  }

  private func location(_ file: EditorMediaFile, session: CommunitySession) -> URL {
    let digest = SHA256.hash(data: Data(session.sessionID.utf8))
      .map { String(format: "%02x", $0) }.joined()
    return directory.appending(path: "\(session.accountID)/\(digest)/\(file.id.uuidString)")
  }

  private func store(
    _ url: URL, kind: EditorMediaFile.Kind, session: CommunitySession
  ) async throws -> EditorMediaFile {
    try check(session)
    let asset = AVURLAsset(url: url)
    let tracks = try await asset.loadTracks(withMediaType: kind == .video ? .video : .audio)
    guard !tracks.isEmpty else { throw EditorMediaError.unsupported }
    if kind == .audio { try await validateAudio(asset, url: url) }
    try check(session)
    let file = EditorMediaFile(id: UUID(), kind: kind)
    let folder = location(file, session: session)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let source = "input." + url.pathExtension.lowercased()
    let name = kind == .video ? "video.mp4" : String(url.lastPathComponent.suffix(100))
    let info = Metadata(kind: kind, name: name, source: source)
    do {
      try FileManager.default.copyItem(at: url, to: folder.appending(path: source))
      try save(info, in: folder)
      return file
    } catch {
      try? FileManager.default.removeItem(at: folder)
      throw error
    }
  }

  private func validateAudio(_ asset: AVAsset, url: URL) async throws {
    let video = try await asset.loadTracks(withMediaType: .video)
    guard video.isEmpty,
      let format = FilesApi.Media.Format(rawValue: url.pathExtension.lowercased()), format != .mp4
    else { throw EditorMediaError.unsupported }
    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    guard size <= Constants.limit else { throw EditorMediaError.tooLarge }
  }

  private func save(_ info: Metadata, in folder: URL) throws {
    try JSONEncoder().encode(info).write(
      to: folder.appending(path: Constants.metadata),
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }

  private func send(
    _ file: EditorMediaFile, folder: URL, session: CommunitySession,
    progress: @escaping @Sendable (EditorMediaProgress) -> Void
  ) async throws -> EditorUploadedMedia {
    let metadata = folder.appending(path: Constants.metadata)
    guard FileManager.default.fileExists(atPath: metadata.path) else {
      throw EditorMediaError.missing
    }
    var info = try JSONDecoder().decode(Metadata.self, from: Data(contentsOf: metadata))
    guard info.kind == file.kind else { throw EditorMediaError.unsupported }
    if let uploaded = info.uploaded { return uploaded }
    let input = folder.appending(path: info.source)
    let output = folder.appending(path: "prepared.mp4")
    let preview = file.kind == .video ? await thumbnail(input) : nil
    progress(.preview(preview, info.name))
    let prepared = try await prepare(input, output: output, kind: file.kind, progress: progress)
    try check(session)
    if let preview, let image = UIImage(data: preview) {
      info.size = image.size
      if info.poster == nil {
        info.poster = try? await uploadPoster(preview, session: session)
        try save(info, in: folder)
      }
    }
    let remote = try await transfer(prepared, info: info, session: session, progress: progress)
    info.remote = remote
    try save(info, in: folder)
    let cacheKind: MediaFileKind = file.kind == .audio ? .audio : .video
    try? await cache.remember(file: prepared, remote: remote, kind: cacheKind)
    try? FileManager.default.removeItem(at: input)
    if output != input { try? FileManager.default.removeItem(at: output) }
    try check(session)
    return EditorUploadedMedia(url: remote, poster: info.poster, size: info.size)
  }

  private func uploadPoster(_ data: Data, session: CommunitySession) async throws -> URL {
    try check(session)
    let id = try await files.uploadAuthorized(
      data, .init(accountID: session.accountID, token: session.token))
    try check(session)
    let url = files.downloadURL(for: id)
    images.remember(data, url)
    return url
  }

  private func prepare(
    _ input: URL, output: URL, kind: EditorMediaFile.Kind,
    progress: @escaping @Sendable (EditorMediaProgress) -> Void
  ) async throws -> URL {
    guard kind == .video else { return input }
    if FileManager.default.fileExists(atPath: output.path) { return output }
    let temp = output.deletingLastPathComponent().appending(path: UUID().uuidString + ".mp4")
    defer { try? FileManager.default.removeItem(at: temp) }
    let result: URL
    do {
      result = try await VideoCompressor.compress(input: input, output: temp) {
        progress(.compressing($0))
      }
    } catch VideoCompressor.Failure.tooLarge {
      throw EditorMediaError.tooLarge
    }
    if result == input { return input }
    try FileManager.default.moveItem(at: result, to: output)
    return output
  }

  private func transfer(
    _ file: URL, info: Metadata, session: CommunitySession,
    progress: @escaping @Sendable (EditorMediaProgress) -> Void
  ) async throws -> URL {
    guard let format = FilesApi.Media.Format(rawValue: file.pathExtension.lowercased()) else {
      throw EditorMediaError.unsupported
    }
    let data = try Data(contentsOf: file, options: .mappedIfSafe)
    guard data.count <= Constants.limit else { throw EditorMediaError.tooLarge }
    progress(.uploading(0))
    let payload = FilesApi.Media(data: data, format: format) { progress(.uploading($0)) }
    try check(session)
    let descriptor = try await files.uploadMedia(
      file: payload, credentials: .init(accountID: session.accountID, token: session.token))
    var url = files.downloadURL(for: descriptor)
    if info.kind == .audio { url.append(queryItems: [.init(name: "name", value: info.name)]) }
    return url
  }

  private func thumbnail(_ url: URL) async -> Data? {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = Constants.thumbnailSize
    guard let image = try? await generator.image(at: .zero).image else { return nil }
    return UIImage(cgImage: image).jpegData(compressionQuality: Constants.thumbnailQuality)
  }
}

private enum Constants {
  static let thumbnailSize = CGSize(width: 720, height: 720)
  static let thumbnailQuality: CGFloat = 0.8
  static let metadata = "info.json"
  static let limit = 20 * 1024 * 1024
}
