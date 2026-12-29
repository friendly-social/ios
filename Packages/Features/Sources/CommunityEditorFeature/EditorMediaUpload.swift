import CommunityMarkdownService
import CommunityProfileService
import Dependencies
import Foundation
import Observation
import UIKit

extension EditorMediaFile {
  var placeholder: String {
    let tag = kind.rawValue
    return "<\(tag) src=\"\(Self.prefix)\(id.uuidString)\" controls></\(tag)>"
  }

  init?(_ media: MarkdownMedia) {
    guard media.url.scheme == Self.scheme, let host = media.url.host,
      let id = UUID(uuidString: host)
    else { return nil }
    self.init(id: id, kind: media.kind == .video ? .video : .audio)
  }

  static let scheme = "friendly-media"
  static let prefix = scheme + "://"
}

@MainActor @Observable final class EditorMediaUpload {
  enum Phase {
    case preparing
    case compressing(Double)
    case uploading(Double)
    case failed
    case tooLarge
    case ready(MarkdownMedia, String)
  }

  let file: EditorMediaFile
  private(set) var phase = Phase.preparing
  private(set) var preview: UIImage?
  private(set) var name = ""
  private let session: CommunitySession
  private let didComplete: () -> Void
  @ObservationIgnored @Dependency(EditorMediaService.self) private var service
  @ObservationIgnored private var generation = 0
  @ObservationIgnored private var paused = false
  @ObservationIgnored private var task: Task<Void, Never>?

  init(file: EditorMediaFile, session: CommunitySession, didComplete: @escaping () -> Void) {
    self.file = file
    self.session = session
    self.didComplete = didComplete
  }

  deinit { task?.cancel() }

  func setNeeded(_ needed: Bool) {
    if needed {
      if paused { start() }
    } else if let task, published == nil, !paused {
      paused = true
      task.cancel()
      self.task = nil
    }
  }

  var published: String? {
    guard case .ready(_, let markup) = phase else { return nil }
    return markup
  }

  func start() {
    guard task == nil, published == nil else { return }
    paused = false
    generation += 1
    let attempt = generation
    phase = .preparing
    let service = service
    task = Task { [weak self, file, session] in
      defer { if self?.generation == attempt { self?.task = nil } }
      do {
        let result = try await service.upload(file: file, session: session) {
          [weak self] progress in
          Task { @MainActor in
            guard self?.generation == attempt else { return }
            self?.apply(progress)
          }
        }
        let kind: MarkdownMedia.Attachment = file.kind == .video ? .video : .audio
        guard
          let markup = kind.markdown(
            for: result.url.absoluteString, poster: result.poster, size: result.size),
          let media = MarkdownMedia.html(markup)
        else { throw EditorMediaError.unsupported }
        guard self?.generation == attempt else { return }
        self?.phase = .ready(media, markup)
        self?.preview = nil
        self?.didComplete()
      } catch EditorMediaError.tooLarge {
        if self?.generation == attempt { self?.phase = .tooLarge }
      } catch {
        guard self?.generation == attempt, !Task.isCancelled else { return }
        self?.phase = .failed
      }
    }
  }
}

private extension EditorMediaUpload {
  private func apply(_ update: EditorMediaProgress) {
    guard task != nil, published == nil else { return }
    switch update {
    case .preview(let data, let name):
      self.name = name
      preview = data.flatMap { UIImage(data: $0) }
    case .compressing(let progress):
      if case .uploading = phase { return }
      phase = .compressing(progress)
    case .uploading(let progress):
      phase = .uploading(progress)
    }
  }
}
