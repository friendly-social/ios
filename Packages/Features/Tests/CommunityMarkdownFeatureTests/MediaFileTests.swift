import Foundation
@testable import MediaFileService
@testable import MediaFileServiceLive
import Synchronization
import Testing

struct MediaFileTests {
  @Test(arguments: [
    ("https://api.getfriend.ly/files/download/12/abc", true),
    ("https://api.getfriend.ly/files/download/12/abc?name=clip.mp4", true),
    ("https://api.getfriend.ly.evil.org/files/download/12/abc", false),
    ("http://api.getfriend.ly/files/download/12/abc", false),
    ("https://api.getfriend.ly/files/download/12", false),
    ("https://api.getfriend.ly/files/download/no/abc", false),
    ("https://api.getfriend.ly:444/files/download/12/abc", false),
    ("https://example.org/files/download/12/abc", false),
  ])
  func identifiesOnlyFriendlyDownloadURLs(_ value: String, _ expected: Bool) throws {
    let url = try #require(URL(string: value))
    #expect(MediaFileService.isHosted(url) == expected)
  }

  @Test(arguments: [
    ("video", "mp4", Data([0, 0, 0, 20, 102, 116, 121, 112, 105, 115, 111, 109])),
    ("audio", "mp3", Data("ID3example".utf8)),
    ("audio", "wav", Data("RIFF0000WAVE".utf8)),
    ("audio", "aiff", Data("FORM0000AIFF".utf8)),
    ("audio", "caf", Data("caff0000".utf8)),
    ("audio", "flac", Data("fLaC0000".utf8)),
    ("audio", "aac", Data([0xff, 0xf1, 0, 0])),
  ])
  func cachesMediaAndReadsWithoutNetwork(_ kindName: String, _ ext: String, _ bytes: Data)
    async throws
  {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let source = directory.appending(path: "source")
    try bytes.write(to: source)
    let remote = try #require(
      URL(string: "https://api.getfriend.ly/files/download/12/hash?name=clip.\(ext)"))
    let kind: MediaFileKind = kindName == "video" ? .video : .audio
    let cache = MediaFileCache(directory: directory.appending(path: "cache"))
    await #expect(cache.cachedURL(remote, kind: kind) == nil)
    try await cache.remember(source, remote: remote, kind: kind)
    let local = try #require(await cache.cachedURL(remote, kind: kind))
    #expect(local.pathExtension == ext)
    #expect(try Data(contentsOf: local) == bytes)
    #expect(try await cache.localURL(remote, kind: kind) == local)
  }

  @Test func rejectsNonMedia() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let source = directory.appending(path: "source")
    try Data("not media".utf8).write(to: source)
    let remote = try #require(
      URL(string: "https://api.getfriend.ly/files/download/12/hash?name=clip.mp3"))
    let cache = MediaFileCache(directory: directory.appending(path: "cache"))
    await #expect(throws: (any Error).self) {
      try await cache.remember(source, remote: remote, kind: .audio)
    }
    await #expect(cache.cachedURL(remote, kind: .audio) == nil)
  }
  @Test func concurrentDownloadsAreDeduplicated() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MediaFixtureProtocol.self]
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel() }
    let cache = MediaFileCache(directory: directory, session: session)
    let remote = try #require(URL(string: "https://api.getfriend.ly/files/download/987654/hash"))
    async let first = cache.localURL(remote, kind: .video)
    async let second = cache.localURL(remote, kind: .video)
    let files = try await [first, second]
    #expect(files[0] == files[1])
    #expect(MediaFixtureProtocol.count(for: remote) == 1)
    #expect(try Data(contentsOf: files[0]) == MediaFixtureProtocol.media)
  }

  @Test func failedDownloadDoesNotCreateCache() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [MediaFixtureProtocol.self]
    let session = URLSession(configuration: configuration)
    defer { session.invalidateAndCancel() }
    let cache = MediaFileCache(directory: directory, session: session)
    let remote = try #require(URL(string: "https://api.getfriend.ly/files/download/987655/hash"))
    await #expect(throws: (any Error).self) {
      _ = try await cache.localURL(remote, kind: .video)
    }
    await #expect(cache.cachedURL(remote, kind: .video) == nil)
  }
}

private final class MediaFixtureProtocol: URLProtocol, @unchecked Sendable {
  static let media = Data([0, 0, 0, 20, 102, 116, 121, 112, 105, 115, 111, 109])
  private static let counts = Mutex<[URL: Int]>([:])

  static func count(for url: URL) -> Int { counts.withLock { $0[url] ?? 0 } }

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url else { return }
    Self.counts.withLock { $0[url, default: 0] += 1 }
    let status = url.path.contains("987655") ? 503 : 200
    guard
      let response = HTTPURLResponse(
        url: url, statusCode: status, httpVersion: nil, headerFields: nil)
    else { return }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Self.media)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
