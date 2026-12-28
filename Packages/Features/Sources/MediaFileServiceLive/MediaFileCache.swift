import CryptoKit
import Foundation
import MediaFileService

package actor MediaFileCache {
  private let directory: URL
  private let session: URLSession
  private var pending: [String: Task<URL, Error>] = [:]

  package init(
    directory: URL = URL.cachesDirectory.appending(path: Constants.directory),
    session: URLSession = .shared
  ) {
    self.directory = directory
    self.session = session
  }

  package func cachedURL(_ remote: URL, kind: MediaFileKind) -> URL? {
    guard MediaFileService.isHosted(remote) else { return nil }
    return existing(key(for: remote, kind: kind))
  }

  package func localURL(_ remote: URL, kind: MediaFileKind) async throws -> URL {
    guard MediaFileService.isHosted(remote) else { return remote }
    let key = key(for: remote, kind: kind)
    if let file = existing(key) {
      try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
      return file
    }
    if let task = pending[key] { return try await task.value }
    let task = Task { try await download(remote, key: key, kind: kind) }
    pending[key] = task
    defer { pending[key] = nil }
    return try await task.value
  }

  package func remember(_ file: URL, remote: URL, kind: MediaFileKind) throws {
    guard MediaFileService.isHosted(remote) else { return }
    try store(file, key: key(for: remote, kind: kind), kind: kind, remote: remote)
  }
}

private extension MediaFileCache {
  private func key(for remote: URL, kind: MediaFileKind) -> String {
    let identity = (kind == .video ? "v" : "a") + remote.path
    return SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
  }

  private func existing(_ key: String) -> URL? {
    for ext in Constants.extensions {
      let file = directory.appending(path: key).appendingPathExtension(ext)
      if FileManager.default.fileExists(atPath: file.path) { return file }
    }
    return nil
  }

  private func download(_ remote: URL, key: String, kind: MediaFileKind) async throws -> URL {
    let delegate = DownloadLimit()
    let request = URLRequest(url: remote, cachePolicy: .reloadIgnoringLocalCacheData)
    let (file, response) = try await session.download(for: request, delegate: delegate)
    defer { try? FileManager.default.removeItem(at: file) }
    guard let response = response as? HTTPURLResponse, response.statusCode == 200,
      let finalURL = response.url, MediaFileService.isHosted(finalURL)
    else { throw CacheError.invalidResponse }
    return try store(file, key: key, kind: kind, remote: remote)
  }

  @discardableResult
  private func store(_ file: URL, key: String, kind: MediaFileKind, remote: URL) throws -> URL {
    let values = try file.resourceValues(forKeys: [.fileSizeKey])
    guard let size = values.fileSize, size > 0, size <= Constants.fileLimit else {
      throw CacheError.invalidSize
    }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    let header = try handle.read(upToCount: 64) ?? Data()
    guard let ext = fileExtension(header, kind: kind, remote: remote) else {
      throw CacheError.unsupported
    }
    let manager = FileManager.default
    try manager.createDirectory(at: directory, withIntermediateDirectories: true)
    let destination = directory.appendingPathComponent(key).appendingPathExtension(ext)
    if file.standardizedFileURL != destination.standardizedFileURL {
      let staging = directory.appendingPathComponent(UUID().uuidString)
      try manager.copyItem(at: file, to: staging)
      defer { try? manager.removeItem(at: staging) }
      if manager.fileExists(atPath: destination.path()) { try manager.removeItem(at: destination) }
      try manager.moveItem(at: staging, to: destination)
    }
    try manager.setAttributes([.modificationDate: Date()], ofItemAtPath: destination.path())
    try? trim(keeping: destination)
    return destination
  }

  private func fileExtension(_ header: Data, kind: MediaFileKind, remote: URL) -> String? {
    let bytes = Array(header)
    if bytes.count >= 12, String(decoding: bytes[4..<8], as: UTF8.self) == "ftyp" {
      let brand = String(decoding: bytes[8..<12], as: UTF8.self)
      let supported = [
        "isom", "iso2", "iso5", "iso6", "mp41", "mp42", "avc1", "M4V ", "M4A ", "M4B ", "qt  ",
      ]
      guard supported.contains(brand) else { return nil }
      return kind == .video ? "mp4" : "m4a"
    }
    if kind == .audio, bytes.count >= 3,
      String(decoding: bytes[0..<3], as: UTF8.self) == "ID3"
        || bytes[0] == 0xff && bytes[1] & 0xe6 == 0xe2
    {
      return "mp3"
    }
    if kind == .audio {
      let name = URLComponents(url: remote, resolvingAgainstBaseURL: false)?
        .queryItems?.first { $0.name == "name" }?.value
      let ext = name.map { URL(fileURLWithPath: $0).pathExtension.lowercased() }
      let marker = String(decoding: bytes.prefix(4), as: UTF8.self)
      if ext == "wav", marker == "RIFF" { return ext }
      if ext == "aiff", marker == "FORM" { return ext }
      if ext == "caf", marker == "caff" { return ext }
      if ext == "flac", marker == "fLaC" { return ext }
      if ext == "aac", bytes.count >= 2, bytes[0] == 0xff, bytes[1] & 0xf6 == 0xf0 { return ext }
    }
    return nil
  }

  private func trim(keeping destination: URL) throws {
    let manager = FileManager.default
    let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
    let files = try manager.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: Array(keys))
    let entries = try files.map { file in
      let values = try file.resourceValues(forKeys: keys)
      return (file, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
    }.sorted { $0.2 < $1.2 }
    var total = entries.reduce(0) { $0 + $1.1 }
    for (file, size, _) in entries where total > Constants.capacity && file != destination {
      try manager.removeItem(at: file)
      total -= size
    }
  }
}

private enum CacheError: Error {
  case invalidResponse
  case invalidSize
  case unsupported
}

private final class DownloadLimit: NSObject, URLSessionDownloadDelegate, Sendable {
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {}

  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) {
    if totalBytesWritten > Constants.fileLimit || totalBytesExpectedToWrite > Constants.fileLimit {
      downloadTask.cancel()
    }
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

private enum Constants {
  static let extensions = ["mp4", "m4a", "mp3", "wav", "aac", "aiff", "caf", "flac"]
  static let directory = "MediaFiles"
  static let fileLimit = 20 * 1024 * 1024
  static let capacity = 256 * 1024 * 1024
}
