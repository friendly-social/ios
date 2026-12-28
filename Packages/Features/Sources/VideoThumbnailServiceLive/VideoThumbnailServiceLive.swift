import AVFoundation
import CryptoKit
import Dependencies
import Foundation
import MediaFileService
import Nuke
import Synchronization
import UIKit

actor VideoThumbnailServiceLive {
  private struct Request {
    let task: Task<CGImage?, Never>
    var subscribers: Set<UUID> = []
  }

  @Dependency(MediaFileService.self) private var cache
  private let memory = Mutex(MemoryCache())
  private lazy var disk: DataCache? = {
    let cache = try? DataCache(name: Constants.cacheName)
    cache?.sizeLimit = Constants.diskLimit
    return cache
  }()
  private var pending: [URL: Request] = [:]

  nonisolated func cachedThumbnail(_ url: URL) -> CGImage? {
    let key = Self.cacheKey(url)
    return memory.withLock { cache in
      let image = cache.images.object(forKey: url as NSURL)
      if image != nil { cache.touch(key) }
      return image
    }
  }

  nonisolated func cachedAspectRatio(_ url: URL) -> CGFloat? {
    let key = Self.cacheKey(url)
    return memory.withLock { cache in
      guard let ratio = cache.ratios[key] else { return nil }
      cache.touch(key)
      return CGFloat(ratio)
    }
  }

  func thumbnail(_ url: URL) async -> CGImage? {
    guard !Task.isCancelled else { return nil }
    if let image = cachedThumbnail(url) { return image }
    let id = UUID()
    var request = pending[url] ?? Request(task: Task { await loadThumbnail(url) })
    request.subscribers.insert(id)
    pending[url] = request
    let task = request.task
    return await withTaskCancellationHandler {
      let image = await task.value
      defer { unsubscribe(id, from: url) }
      return Task.isCancelled ? nil : image
    } onCancel: {
      Task { await self.unsubscribe(id, from: url) }
    }
  }
}

private extension VideoThumbnailServiceLive {
  private struct MemoryCache {
    let images = NSCache<NSURL, CGImage>()
    var ratios =
      UserDefaults.standard.dictionary(forKey: Constants.ratiosKey) as? [String: Double] ?? [:]

    var recency: [String: Int]
    private var sequence: Int

    init() {
      images.totalCostLimit = Constants.byteLimit
      let saved =
        UserDefaults.standard.dictionary(forKey: Constants.recencyKey) as? [String: Int] ?? [:]
      let existing = ratios
      recency = saved.filter { existing[$0.key] != nil }
      sequence = recency.values.max() ?? 0
    }

    mutating func touch(_ key: String) {
      guard ratios[key] != nil || recency[key] != nil else { return }
      sequence += 1
      recency[key] = sequence
    }
  }

  private static func cacheKey(_ url: URL) -> String {
    Data(SHA256.hash(data: Data(url.absoluteString.utf8))).base64EncodedString()
  }

  private func loadThumbnail(_ url: URL) async -> CGImage? {
    guard !Task.isCancelled else { return nil }
    let key = Self.cacheKey(url)
    if let data = disk?.cachedData(for: key), let image = UIImage(data: data)?.cgImage {
      remember(image, url: url, key: key)
      return image
    }
    let source = MediaFileService.isHosted(url)
      ? await cache.cachedURL(remote: url, kind: .video) : url
    guard let source, let image = await Self.generate(source), !Task.isCancelled else { return nil }
    remember(image, url: url, key: key)
    if let data = UIImage(cgImage: image).jpegData(compressionQuality: Constants.quality) {
      disk?.storeData(data, for: key)
    }
    return image
  }

  private func remember(_ image: CGImage, url: URL, key: String) {
    let ratio = Double(image.width) / Double(image.height)
    let updated = memory.withLock { cache -> ([String: Double], [String: Int])? in
      cache.images.setObject(image, forKey: url as NSURL, cost: image.bytesPerRow * image.height)
      let changed = cache.ratios[key] != ratio
      cache.ratios[key] = ratio
      cache.touch(key)
      guard changed else { return nil }
      if cache.ratios.count > Constants.ratioLimit,
        let oldest = cache.ratios.keys.min(by: {
          cache.recency[$0, default: 0] < cache.recency[$1, default: 0]
        })
      {
        cache.ratios.removeValue(forKey: oldest)
        cache.recency.removeValue(forKey: oldest)
      }
      return (cache.ratios, cache.recency)
    }
    if let (ratios, recency) = updated {
      UserDefaults.standard.set(ratios, forKey: Constants.ratiosKey)
      UserDefaults.standard.set(recency, forKey: Constants.recencyKey)
    }
  }

  private func unsubscribe(_ id: UUID, from url: URL) {
    guard pending[url]?.subscribers.remove(id) != nil else { return }
    if pending[url]?.subscribers.isEmpty == true {
      pending.removeValue(forKey: url)?.task.cancel()
    }
  }

  private static func generate(_ url: URL) async -> CGImage? {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = Constants.thumbnailSize
    return try? await generator.image(at: .zero).image
  }
}

private enum Constants {
  static let cacheName = "VideoThumbnails"
  static let recencyKey = "VideoThumbnails.lastUse"
  static let ratiosKey = "VideoThumbnails.aspectRatios"
  static let diskLimit = 32 * 1024 * 1024
  static let ratioLimit = 512
  static let quality: CGFloat = 0.85
  static let thumbnailSize = CGSize(width: 640, height: 360)
  static let byteLimit = 16 * 1024 * 1024
}
