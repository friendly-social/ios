@preconcurrency import AVFoundation
import Foundation

nonisolated enum VideoCompressor {
  enum Failure: Error {
    case invalid
    case encoding
    case tooLarge
    case outputExists
  }

  static func compress(
    input: URL, output: URL, progress: @escaping @Sendable (Double) -> Void
  ) async throws -> URL {
    try Task.checkCancellation()
    let asset = AVURLAsset(url: input)
    guard let video = try await asset.loadTracks(withMediaType: .video).first else {
      throw Failure.invalid
    }
    let audio = try await asset.loadTracks(withMediaType: .audio).first
    let duration = try await asset.load(.duration).seconds
    let size = try fileSize(input)
    let natural = try await video.load(.naturalSize)
    let transform = try await video.load(.preferredTransform)
    let codec = try await video.load(.formatDescriptions).first?.mediaSubType.rawValue
    let audioCodec = try await audio?.load(.formatDescriptions).first?.mediaSubType.rawValue
    guard duration.isFinite, duration > 0, size > 0, natural.width > 0, natural.height > 0 else {
      throw Failure.invalid
    }
    if input.pathExtension.lowercased() == "mp4", size <= Constants.limit,
      codec == kCMVideoCodecType_H264, audio == nil || audioCodec == kAudioFormatMPEG4AAC
    {
      progress(1)
      return input
    }
    guard input.standardizedFileURL != output.standardizedFileURL,
      !FileManager.default.fileExists(atPath: output.path)
    else { throw Failure.outputExists }
    do {
      try await transcode(
        asset, video: video, audio: audio, duration: duration, natural: natural,
        transform: transform, output: output, progress: progress)
      return output
    } catch {
      try? FileManager.default.removeItem(at: output)
      throw error
    }
  }
}

private extension VideoCompressor {
  private static func fileSize(_ url: URL) throws -> Int {
    let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
    return (attributes[.size] as? NSNumber)?.intValue ?? 0
  }

  private static func transcode(
    _ asset: AVAsset, video: AVAssetTrack, audio: AVAssetTrack?, duration: Double,
    natural: CGSize, transform: CGAffineTransform, output: URL,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    let audioRate = audio == nil ? 0 : Constants.audioRate
    let budget = Double(Constants.target * 8) * 0.94 / duration - Double(audioRate)
    guard budget.isFinite, budget >= Double(Constants.minimumRate) else { throw Failure.tooLarge }
    var rate = Int(min(budget, Double(Constants.maximumRate)))
    for pass in 0..<Constants.passes {
      try Task.checkCancellation()
      let frame = dimensions(natural, rate: rate)
      guard frame.width >= 2, frame.height >= 2 else { throw Failure.invalid }
      let rect = CGRect(origin: .zero, size: frame).applying(transform)
      var orientation = transform
      orientation.tx -= rect.minX
      orientation.ty -= rect.minY
      try await encode(
        asset, video: video, audio: audio, frame: frame, transform: orientation,
        rate: rate, audioRate: audioRate, duration: duration, output: output
      ) { fraction in
        let remaining = pow(0.1, Double(pass))
        progress(1 - remaining + 0.9 * remaining * fraction)
      }
      try Task.checkCancellation()
      let bytes = try fileSize(output)
      if bytes > 0, bytes <= Constants.target {
        progress(1)
        return
      }
      guard bytes > 0 else { throw Failure.encoding }
      try FileManager.default.removeItem(at: output)
      rate = Int(Double(rate) * Double(Constants.target) / Double(bytes) * 0.9)
      guard rate >= Constants.minimumRate else { throw Failure.tooLarge }
    }
    throw Failure.tooLarge
  }

  private static func dimensions(_ size: CGSize, rate: Int) -> CGSize {
    let short: CGFloat =
      switch rate {
      case 4_000_000...: 1080
      case 1_800_000...: 720
      case 1_000_000...: 540
      case 600_000...: 480
      default: 360
      }
    let scale = min(1, short / min(size.width, size.height))
    return CGSize(
      width: floor(size.width * scale / 2) * 2, height: floor(size.height * scale / 2) * 2)
  }

  private static func encode(
    _ asset: AVAsset, video: AVAssetTrack, audio: AVAssetTrack?, frame: CGSize,
    transform: CGAffineTransform, rate: Int, audioRate: Int, duration: Double, output: URL,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    let job = try EncodingJob(
      asset: asset, video: video, audio: audio, frame: frame, transform: transform,
      rate: rate, audioRate: audioRate, duration: duration, output: output, progress: progress
    )
    try await withTaskCancellationHandler {
      try await job.run()
    } onCancel: {
      job.cancel()
    }
  }
}

// All reader/writer state and the continuation are confined to one serial queue.
private final class EncodingJob: @unchecked Sendable {
  private let reader: AVAssetReader
  private let writer: AVAssetWriter
  private let streams: [(AVAssetReaderTrackOutput, AVAssetWriterInput)]
  private let duration: Double
  private let progress: @Sendable (Double) -> Void
  private let queue = DispatchQueue(label: "friendly.media.encode", qos: .userInitiated)
  private var continuation: CheckedContinuation<Void, Error>?
  private var finished = Set<Int>()
  private var cancelled = false
  private var lastProgress = -1

  init(
    asset: AVAsset, video: AVAssetTrack, audio: AVAssetTrack?, frame: CGSize,
    transform: CGAffineTransform, rate: Int, audioRate: Int, duration: Double, output: URL,
    progress: @escaping @Sendable (Double) -> Void
  ) throws {
    reader = try AVAssetReader(asset: asset)
    writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true
    self.duration = duration
    self.progress = progress
    streams = Self.makeStreams(
      video: video, audio: audio, frame: frame, transform: transform, rate: rate,
      audioRate: audioRate)
    for (source, dest) in streams {
      guard reader.canAdd(source), writer.canAdd(dest) else {
        throw VideoCompressor.Failure.invalid
      }
      source.alwaysCopiesSampleData = false
      reader.add(source)
      writer.add(dest)
    }
  }

  func cancel() {
    queue.async {
      self.cancelled = true
      self.fail(CancellationError())
    }
  }

  func run() async throws {
    try Task.checkCancellation()
    try await withCheckedThrowingContinuation { continuation in
      queue.async { self.begin(continuation) }
    }
  }
}

private extension EncodingJob {
  private static func makeStreams(
    video: AVAssetTrack, audio: AVAssetTrack?, frame: CGSize, transform: CGAffineTransform,
    rate: Int, audioRate: Int
  ) -> [(AVAssetReaderTrackOutput, AVAssetWriterInput)] {
    let source = AVAssetReaderTrackOutput(
      track: video,
      outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
      ])
    let dest = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: Int(frame.width),
        AVVideoHeightKey: Int(frame.height),
        AVVideoCompressionPropertiesKey: [
          AVVideoAverageBitRateKey: rate,
          AVVideoMaxKeyFrameIntervalDurationKey: 2,
          AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        ],
      ])
    dest.transform = transform
    var streams = [(source, dest)]
    if let audio {
      streams.append(
        (
          AVAssetReaderTrackOutput(
            track: audio, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM]),
          AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: [
              AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000,
              AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: audioRate,
            ])
        ))
    }
    return streams
  }

  private func begin(_ result: CheckedContinuation<Void, Error>) {
    continuation = result
    guard !cancelled else { return fail(CancellationError()) }
    guard writer.startWriting(), reader.startReading() else {
      return fail(reader.error ?? writer.error ?? VideoCompressor.Failure.encoding)
    }
    writer.startSession(atSourceTime: .zero)
    for index in streams.indices {
      streams[index].1.requestMediaDataWhenReady(on: queue) { [weak self] in
        self?.process(index)
      }
    }
  }

  private func process(_ index: Int) {
    guard continuation != nil, !finished.contains(index) else { return }
    let (source, destination) = streams[index]
    while destination.isReadyForMoreMediaData {
      guard let sample = source.copyNextSampleBuffer() else {
        return finishStream(index)
      }
      guard destination.append(sample) else {
        return fail(writer.error ?? VideoCompressor.Failure.encoding)
      }
      if destination.mediaType == .video { report(sample.presentationTimeStamp.seconds) }
    }
    if reader.status == .failed || writer.status == .failed {
      fail(reader.error ?? writer.error ?? VideoCompressor.Failure.encoding)
    }
  }

  private func report(_ seconds: Double) {
    guard seconds.isFinite else { return }
    let fraction = min(0.99, max(0, seconds / duration))
    let percent = Int(fraction * 100)
    guard percent > lastProgress else { return }
    lastProgress = percent
    progress(fraction)
  }

  private func finishStream(_ index: Int) {
    finished.insert(index)
    streams[index].1.markAsFinished()
    guard finished.count == streams.count else { return }
    guard reader.status == .completed else {
      return fail(reader.error ?? VideoCompressor.Failure.encoding)
    }
    writer.finishWriting {
      self.queue.async {
        guard let continuation = self.continuation else { return }
        guard self.writer.status == .completed else {
          return self.fail(self.writer.error ?? VideoCompressor.Failure.encoding)
        }
        self.continuation = nil
        continuation.resume()
      }
    }
  }

  private func fail(_ error: Error) {
    guard let continuation else { return }
    self.continuation = nil
    if reader.status == .reading { reader.cancelReading() }
    if writer.status == .writing { writer.cancelWriting() }
    continuation.resume(throwing: error)
  }
}

private enum Constants {
  static let limit = 20 * 1024 * 1024
  static let target = 19 * 1024 * 1024
  static let audioRate = 96_000
  static let minimumRate = 150_000
  static let maximumRate = 10_000_000
  static let passes = 3
}
