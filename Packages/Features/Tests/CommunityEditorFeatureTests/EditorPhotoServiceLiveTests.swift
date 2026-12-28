import AVFoundation
@testable import CommunityEditorFeature
@testable import CommunityEditorFeatureLive
import CommunityProfileService
import CustomDump
import Dependencies
import FilesApi
import FilesApiLive
import Foundation
import ImageService
@testable import ImageServiceLive
@testable import MediaFileService
import Models
import Networking
import Nuke
import Synchronization
import Testing
import UIKit

@MainActor struct EditorPhotoServiceLiveTests {
  private let session = CommunitySession(accountID: 7, token: "token", sessionID: "session")
  private let url = URL(string: "https://example.com/uploaded.jpg")!

  @Test func audioRetryReusesOriginalAndDoesNotUploadTwiceAfterReopening() async throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let input = directory.appending(path: "Recording & test.wav")
    try writeAudio(input)
    let calls = MediaCallCount()
    let live = try mediaClient(directory, calls: calls)
    let file = try await live.stage(.file(input), session: session)
    #expect(file.kind == .audio)
    try FileManager.default.removeItem(at: input)
    await #expect(throws: FilesApi.Error.self) {
      try await live.upload(file, session: session) { _ in }
    }
    let url = try await live.upload(file, session: session) { _ in }
    let name = URLComponents(url: url.url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
    #expect(name == "Recording & test.wav")
    let reopened = try mediaClient(directory, calls: calls)
    let restored = try await reopened.upload(file, session: session) { _ in }
    #expect(restored == url)
    #expect(calls.value == 2)
  }

  @Test func mediaUploadRejectsAnotherSession() async throws {
    let live = try mediaClient(URL.temporaryDirectory, calls: MediaCallCount())
    let other = CommunitySession(accountID: 8, token: "other", sessionID: "different")
    let file = EditorMediaFile(id: UUID(), kind: .video)
    await #expect(throws: CancellationError.self) {
      try await live.upload(file, session: other) { _ in }
    }
  }

  @Test(arguments: [0, 1]) func audioSizeBoundary(extraBytes: Int) async throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let input = directory.appending(path: "boundary.wav")
    try writeAudio(input)
    let handle = try FileHandle(forWritingTo: input)
    try handle.truncate(atOffset: UInt64(20 * 1024 * 1024 + extraBytes))
    try handle.close()
    let live = try mediaClient(directory, calls: MediaCallCount())
    if extraBytes == 0 {
      let file = try await live.stage(.file(input), session: session)
      #expect(file.kind == .audio)
    } else {
      await #expect(throws: EditorMediaError.tooLarge) {
        try await live.stage(.file(input), session: session)
      }
    }
  }

  @Test(arguments: ["wav", "mp4"])
  func corruptMediaCannotBeStaged(extensionName: String) async throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let input = directory.appending(path: "corrupt.\(extensionName)")
    try Data("invalid media".utf8).write(to: input)
    let live = try mediaClient(directory, calls: MediaCallCount())
    await #expect(throws: (any Error).self) {
      try await live.stage(.file(input), session: session)
    }
  }

  @Test func interruptedMediaUploadRetriesOriginalMultipartContent() async throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let input = directory.appending(path: "recording.wav")
    try writeAudio(input)
    let original = try Data(contentsOf: input)
    let calls = MediaCallCount()
    let transport = interruptedTransport(original: original, calls: calls)
    let files = filesClient(transport)
    let credentials = session
    let live = withDependencies {
      $0[CommunityProfileService.self].isCurrentSession = { $0 == credentials }
      $0[FilesApi.self] = files
      $0[MediaFileService.self].remember = { _, _, _ in }
    } operation: { EditorMediaServiceLive(directory: directory) }
    let file = try await live.stage(.file(input), session: session)
    try FileManager.default.removeItem(at: input)
    let fractions = Mutex<[Double]>([])
    await #expect(throws: FilesApi.Error.self) {
      try await live.upload(file, session: session) { event in
        if case .uploading(let fraction) = event { fractions.withLock { $0.append(fraction) } }
      }
    }
    #expect(fractions.withLock { $0 } == [0, 0.5])
    let uploaded = try await live.upload(file, session: session) { _ in }
    #expect(uploaded.url.lastPathComponent == String(repeating: "a", count: 256))
    #expect(calls.value == 2)
  }

  @Test func corruptStoredPhotoKeepsFeatureErrorContract() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let live = try liveClient(directory: directory, files: FilesApi())
    let id = UUID()
    _ = try await live.restore(id, fallback: imageData(), session: session)
    let files = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
    let record = try #require(files.allObjects.compactMap { $0 as? URL }.first { $0.pathExtension == "json" })
    try Data("corrupt".utf8).write(to: record)
    await #expect(throws: EditorPhotoError.unavailable) {
      try await live.restore(id, fallback: nil, session: session)
    }
  }

  @Test func blockedPhotoDirectoryKeepsFeatureErrorContract() async throws {
    let parent = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: parent) }
    let directory = parent.appending(component: "Photos")
    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
    try Data().write(to: directory)
    var profile = CommunityProfileService()
    profile.isCurrentSession = { _ in true }
    let blocked = withDependencies { $0[CommunityProfileService.self] = profile } operation: {
      EditorPhotoServiceLive(directory: directory)
    }
    await #expect(throws: EditorPhotoError.unavailable) {
      try await blocked.restore(UUID(), fallback: imageData(), session: session)
    }
  }

  @Test func restorePreservesMissingOriginalAndInvalidImageErrors() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let live = try liveClient(directory: directory, files: FilesApi())
    await #expect(throws: EditorPhotoError.missingOriginal) {
      try await live.restore(UUID(), fallback: nil, session: session)
    }
    await #expect(throws: EditorPhotoError.invalidImage) {
      try await live.restore(UUID(), fallback: Data("invalid".utf8), session: session)
    }
  }

  @Test func invalidPreviewURLKeepsFeatureErrorContract() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let live = try liveClient(directory: directory, files: FilesApi())
    do {
      _ = try await live.preview(URL(fileURLWithPath: "/image.jpg"))
      Issue.record("Expected invalid image error for a file URL")
    } catch EditorPhotoError.invalidImage {}
  }

  @Test func uploadedImageIsAvailableInNewEditorBeforeMount() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let live = try liveClient(directory: directory, files: recordingFiles(UploadRecorder(file: try fileDescriptor())))
    let id = UUID()
    let content = try await live.restore(id, fallback: imageData(), session: session)
    let uploaded = try await live.upload(id, session: session)
    let service = photoClient(live)
    let model = withDependencies { $0[EditorPhotoService.self] = service } operation: {
      CommunityEditorViewModel(source: "![](\(uploaded))")
    }
    model.start(session: session)
    let photo = try #require(model.text.attribute(.attachment, at: 0,
      effectiveRange: nil) as? PhotoAttachment)
    #expect(photo.hasLoadedPreview)
    let image = try #require(UIImage(data: content.preview))
    let bounds = photo.displayBounds(in: nil)
    expectNoDifference(bounds.height / bounds.width, image.size.height / image.size.width)
  }

  @Test func productionUploadSendsSessionAndOriginalFileSize() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let transport = HTTPTransport(data: { _ in throw URLError(.unsupportedURL) }, upload: { request, body in
      expectNoDifference(request.url?.path, "/files/upload")
      expectNoDifference(request.httpMethod, "POST")
      expectNoDifference(request.value(forHTTPHeaderField: "X-User-Id"), "7")
      expectNoDifference(request.value(forHTTPHeaderField: "X-Token"), "token")
      let size = try #require(request.value(forHTTPHeaderField: "X-File-Size").flatMap(Int.init))
      let content = try Self.multipartContent(request, body: body)
      expectNoDifference(size, content.count)
      #expect(content.starts(with: [0xff, 0xd8]))
      return Self.uploadResponse(status: 200)
    })
    let live = try liveClient(directory: directory, files: filesClient(transport))
    let id = UUID()
    _ = try await live.restore(id, fallback: imageData(), session: session)
    let uploaded = try await live.upload(id, session: session)
    expectNoDifference(uploaded.absoluteString,
      "https://example.com/files/download/1200/" + String(repeating: "a", count: 256))
  }

  @Test(arguments: [400, 401, 503]) func rejectedUploadKeepsOriginalForRetry(status: Int) async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let rejected = Mutex(true)
    let transport = HTTPTransport(data: { _ in throw URLError(.unsupportedURL) }, upload: { _, _ in
      Self.uploadResponse(status: rejected.withLock { $0 } ? status : 200)
    })
    let live = try liveClient(directory: directory, files: filesClient(transport))
    let id = UUID()
    let original = try await live.restore(id, fallback: imageData(), session: session)
    await #expect(throws: EditorPhotoError.unavailable) { try await live.upload(id, session: session) }
    let pending = try await live.restore(id, fallback: nil, session: session)
    expectNoDifference(pending.preview, original.preview)
    expectNoDifference(pending.uploadedURL, nil)
    rejected.withLock { $0 = false }
    let uploaded = try await live.upload(id, session: session)
    let completed = try await live.restore(id, fallback: nil, session: session)
    expectNoDifference(completed.uploadedURL, uploaded)
  }

  @Test func liveServicePreparesJPEGAndUsesFilesAPIOnce() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let uploads = UploadRecorder(file: try fileDescriptor())
    let live = try liveClient(directory: directory, files: recordingFiles(uploads))
    let id = UUID()
    let source = try imageData()
    _ = try await live.restore(id, fallback: source, session: session)
    let first = try await live.upload(id, session: session)
    let second = try await live.upload(id, session: session)
    expectNoDifference(first, url)
    expectNoDifference(second, url)
    let data = await uploads.values
    expectNoDifference(data.count, 1)
    let jpeg = try #require(data.first)
    #expect(jpeg.starts(with: [0xff, 0xd8]))
    let image = try #require(UIImage(data: jpeg))
    #expect(max(image.size.width, image.size.height) <= 2048)
  }

  @Test func expiredSessionCannotStartOrFinishUpload() async throws {
    let directory = FileManager.default.temporaryDirectory.appending(component: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let current = Mutex(true)
    let upload = LateUpload()
    var files = FilesApi()
    files.uploadAuthorized = { _, _ in try await upload.wait() }
    files.downloadURL = { _ in URL(string: "https://example.com/photo.jpg")! }
    let live = try liveClient(directory: directory, files: files, isCurrent: { current.withLock { $0 } })
    let id = UUID()
    let data = try #require(UIImage(systemName: "photo")?.pngData())
    _ = try await live.restore(id, fallback: data, session: session)
    let task = Task { try await live.upload(id, session: session) }
    await upload.started()
    current.withLock { $0 = false }
    await upload.finish()
    await #expect(throws: CancellationError.self) { try await task.value }
    await #expect(throws: CancellationError.self) { try await live.upload(id, session: session) }
  }
}

private extension EditorPhotoServiceLiveTests {
  private func photoClient(_ live: EditorPhotoServiceLive) -> EditorPhotoService {
    .init(
      selectionData: { try await live.selectionData($0) },
      restore: { try await live.restore($0, fallback: $1, session: $2) },
      upload: { try await live.upload($0, session: $1) },
      preview: { try await live.preview($0) },
      cachedPreview: { live.cachedPreview($0) }
    )
  }

  private func filesClient(_ transport: HTTPTransport) -> FilesApi {
    let client = HTTPClient(baseURL: URL(string: "https://example.com")!, transport: transport)
    return withDependencies { $0[HTTPClient.self] = client } operation: { FilesApi.liveValue }
  }

  nonisolated private static func uploadResponse(status: Int) -> HTTPResponse {
    let hash = String(repeating: "a", count: 256)
    return .init(data: Data("{\"id\":1200,\"accessHash\":\"\(hash)\"}".utf8), statusCode: status)
  }

  nonisolated private static func multipartContent(_ request: URLRequest, body: Data) throws -> Data {
    let type = try #require(request.value(forHTTPHeaderField: "Content-Type"))
    let boundary = try #require(type.components(separatedBy: "boundary=").last)
    let start = try #require(body.range(of: Data("\r\n\r\n".utf8)))
    let end = try #require(body.range(of: Data("\r\n--\(boundary)--\r\n".utf8)))
    return body.subdata(in: start.upperBound..<end.lowerBound)
  }

  private func recordingFiles(_ recorder: UploadRecorder) -> FilesApi {
    let url = url
    var files = FilesApi()
    files.uploadAuthorized = { data, credentials in
      expectNoDifference(credentials, .init(accountID: 7, token: "token"))
      return await recorder.upload(data)
    }
    files.downloadURL = { request in
      expectNoDifference(request.id, 1200)
      return url
    }
    return files
  }

  private func liveClient(
    directory: URL, files: FilesApi, isCurrent: @escaping @Sendable () -> Bool = { true }
  ) throws -> EditorPhotoServiceLive {
    let session = session
    var profile = CommunityProfileService()
    profile.isCurrentSession = { $0 == session && isCurrent() }
    let cache = try DataCache(path: directory.appending(path: "Previews"))
    let pipeline = ImagePipeline { configuration in
      configuration.dataCache = cache
      configuration.imageCache = ImageCache()
    }
    let images = ImageServiceLive(pipeline: pipeline)
    return withDependencies {
      $0[ImageService.self] = .init(prepare: { images.prepare() }, load: { try await images.load($0) },
        cached: { images.cached($0) }, remember: { images.remember($0, for: $1) })
      $0[FilesApi.self] = files
      $0[CommunityProfileService.self] = profile
    } operation: {
      EditorPhotoServiceLive(directory: directory)
    }
  }

  private func imageData() throws -> Data {
    try #require(UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 1500)).image {
      $0.fill(CGRect(x: 0, y: 0, width: 3000, height: 1500))
    }.pngData())
  }

  private func writeAudio(_ url: URL) throws {
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4410))
    buffer.frameLength = buffer.frameCapacity
    let audio = try AVAudioFile(forWriting: url, settings: format.settings)
    try audio.write(from: buffer)
  }

  private func interruptedTransport(original: Data, calls: MediaCallCount) -> HTTPTransport {
    var transport = HTTPTransport()
    transport.uploadWithProgress = { request, body, progress in
      #expect(request.value(forHTTPHeaderField: "X-User-Id") == "7")
      #expect(request.value(forHTTPHeaderField: "X-Token") == "token")
      #expect(try Self.multipartContent(request, body: body) == original)
      if calls.increment() == 1 {
        progress.report(0.5)
        throw URLError(.networkConnectionLost)
      }
      progress.report(1)
      return Self.uploadResponse(status: 200)
    }
    return transport
  }

  private func mediaClient(
    _ directory: URL, calls: MediaCallCount
  ) throws -> EditorMediaServiceLive {
    let credentials = session
    let remote = try #require(URL(string: "https://api.getfriend.ly/files/download/1/test"))
    let descriptor = try fileDescriptor()
    return withDependencies {
      $0[CommunityProfileService.self].isCurrentSession = { $0 == credentials }
      $0[FilesApi.self].uploadMedia = { file, auth in
        #expect(auth.accountID == credentials.accountID)
        #expect(file.format == .wav)
        let count = calls.increment()
        if count == 1 { throw FilesApi.Error.serverError(statusCode: 503) }
        return descriptor
      }
      $0[FilesApi.self].downloadURL = { _ in remote }
      $0[MediaFileService.self].remember = { _, _, _ in }
    } operation: { EditorMediaServiceLive(directory: directory) }
  }

  private func fileDescriptor() throws -> FileDescriptor {
    try FileDescriptor(id: FileId(1200), accessHash: FileAccessHash(String(repeating: "a", count: 256)))
  }
}

private actor UploadRecorder {
  private(set) var values: [Data] = []
  private let file: FileDescriptor
  init(file: FileDescriptor) { self.file = file }

  func upload(_ data: Data) -> FileDescriptor { values.append(data); return file }
}

private actor LateUpload {
  private var completion: CheckedContinuation<FileDescriptor, Error>?
  private var start: CheckedContinuation<Void, Never>?

  func wait() async throws -> FileDescriptor {
    try await withCheckedThrowingContinuation {
      completion = $0
      start?.resume()
      start = nil
    }
  }

  func started() async {
    if completion != nil { return }
    await withCheckedContinuation { start = $0 }
  }

  func finish() {
    let file = try! FileDescriptor(id: FileId(1200), accessHash: FileAccessHash(String(repeating: "a", count: 256)))
    completion?.resume(returning: file)
    completion = nil
  }
}

private final class MediaCallCount: Sendable {
  private let count = Mutex(0)
  var value: Int { count.withLock { $0 } }

  func increment() -> Int {
    count.withLock {
      $0 += 1
      return $0
    }
  }
}
