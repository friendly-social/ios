@preconcurrency import AVFoundation
@testable import CommunityEditorFeatureLive
import Foundation
import Synchronization
import Testing

struct VideoCompressorTests {
  @Test func validMP4PassesThroughAndOversizedVideoIsReencoded() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let input = directory.appendingPathComponent("source.mp4")
    let output = directory.appendingPathComponent("result.mp4")
    try await makeClip(at: input)
    let unchanged = try await VideoCompressor.compress(input: input, output: output) { _ in }
    #expect(unchanged == input)
    #expect(!FileManager.default.fileExists(atPath: output.path))
    try padClip(at: input)
    let result = try await VideoCompressor.compress(input: input, output: output) { _ in }
    #expect(result == output)
    let size = try #require(output.resourceValues(forKeys: [.fileSizeKey]).fileSize)
    #expect(size > 0 && size <= 19 * 1024 * 1024)
    let asset = AVURLAsset(url: result)
    let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
    let dimensions = try await track.load(.naturalSize)
    let transform = try await track.load(.preferredTransform)
    let oriented = CGRect(origin: .zero, size: dimensions).applying(transform).standardized.size
    #expect(oriented.width == 96 && oriented.height == 64)
    let duration = try await asset.load(.duration).seconds
    #expect(abs(duration - 1) < 0.1)
  }

  @Test func cancellationAfterFirstFrameFinishesAndDeletesPartialFile() async throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let input = directory.appending(path: "source.mp4")
    let output = directory.appending(path: "result.mp4")
    try await makeClip(at: input)
    try padClip(at: input)
    let handle = Mutex<Task<URL, Error>?>(nil)
    let work = Task {
      try await VideoCompressor.compress(input: input, output: output) { _ in
        handle.withLock { $0?.cancel() }
      }
    }
    handle.withLock { $0 = work }
    defer { handle.withLock { $0 = nil } }
    await #expect(throws: CancellationError.self) { try await work.value }
    #expect(!FileManager.default.fileExists(atPath: output.path))
    #expect(FileManager.default.fileExists(atPath: input.path))
  }

  @Test func invalidInputDoesNotCreateOutput() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let input = directory.appendingPathComponent("invalid.mp4")
    let output = directory.appendingPathComponent("output.mp4")
    try Data("invalid".utf8).write(to: input)
    await #expect(throws: (any Error).self) {
      try await VideoCompressor.compress(input: input, output: output) { _ in }
    }
    #expect(!FileManager.default.fileExists(atPath: output.path))
  }

  @Test func cancellationPreservesExistingOutput() async throws {
    let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try Data([1, 2, 3]).write(to: output)
    defer { try? FileManager.default.removeItem(at: output) }
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return try await VideoCompressor.compress(input: output, output: output) { _ in }
    }
    await #expect(throws: CancellationError.self) { try await task.value }
    #expect(try Data(contentsOf: output) == Data([1, 2, 3]))
  }
}

private extension VideoCompressorTests {
  func padClip(at url: URL) throws {
    let file = try FileHandle(forWritingTo: url)
    defer { try? file.close() }
    try file.seekToEnd()
    let size = 21 * 1024 * 1024
    var header = UInt32(size).bigEndian
    try withUnsafeBytes(of: &header) { try file.write(contentsOf: Data($0)) }
    try file.write(contentsOf: Data("free".utf8))
    try file.write(contentsOf: Data(repeating: 0, count: size - 8))
  }

  func makeClip(at url: URL) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: 64,
        AVVideoHeightKey: 96,
      ])
    input.transform = CGAffineTransform(rotationAngle: .pi / 2)
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 64,
        kCVPixelBufferHeightKey as String: 96,
      ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? VideoCompressor.Failure.encoding }
    writer.startSession(atSourceTime: .zero)
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, 64, 96, kCVPixelFormatType_32BGRA, nil, &buffer)
    let pixel = try #require(buffer)
    CVPixelBufferLockBaseAddress(pixel, [])
    if let base = CVPixelBufferGetBaseAddress(pixel) {
      memset(base, 80, CVPixelBufferGetDataSize(pixel))
    }
    CVPixelBufferUnlockBaseAddress(pixel, [])
    for frame in 0..<30 {
      while !input.isReadyForMoreMediaData {
        try Task.checkCancellation()
        guard writer.status == .writing else {
          throw writer.error ?? VideoCompressor.Failure.encoding
        }
        try await Task.sleep(for: .milliseconds(2))
      }
      guard adaptor.append(pixel, withPresentationTime: CMTime(value: Int64(frame), timescale: 30))
      else { throw writer.error ?? VideoCompressor.Failure.encoding }
    }
    input.markAsFinished()
    await writer.finishWriting()
    guard writer.status == .completed else {
      throw writer.error ?? VideoCompressor.Failure.encoding
    }
  }
}
