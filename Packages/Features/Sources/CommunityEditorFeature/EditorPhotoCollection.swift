import CommunityProfileService
import Dependencies
import PhotosUI
import SwiftUI
import UIKit

@MainActor final class EditorPhotoCollection {
  @Dependency(EditorPhotoService.self) private var photoService
  private let assets = NSHashTable<PhotoAttachment>(options: [
    .weakMemory, .objectPointerPersonality,
  ])
  private var previewLoads: [URL: Task<Void, Never>] = [:]
  let uploads = EditorPhotoUploads()
  weak var view: PhotoTextArea?

  deinit { previewLoads.values.forEach { $0.cancel() } }

  func prepare(
    _ item: PhotosPickerItem, session: CommunitySession
  ) async throws -> PhotoAttachment {
    let data = try await photoService.selectionData(item)
    try Task.checkCancellation()
    return try await prepare(data, session: session)
  }

  func photos(in text: NSAttributedString) -> [PhotoAttachment] {
    var values: [PhotoAttachment] = []
    EditorTextRuns.enumerate(text) { attributes, _ in
      if let photo = attributes[.attachment] as? PhotoAttachment { values.append(photo) }
    }
    return values
  }

  func decode(
    _ source: EditorDocument, replacing text: NSAttributedString, mentions: [String: String]
  ) -> NSAttributedString {
    var previews = loadedPhotoPreviews(in: text)
    let service = photoService
    return PhotoMarkdownCodec.decode(source, mentions: mentions) { url in
      if let image = previews[url] { return image }
      guard let data = service.cachedPreview(url), let image = PhotoImagePreview.decode(data) else {
        return nil
      }
      previews[url] = image
      return image
    }
  }

  func add(_ photo: PhotoAttachment, session: CommunitySession?, retry: @escaping () -> Void) {
    assets.add(photo)
    photo.presentation.retry = retry
    if photo.ready {
      if view != nil { loadPreview(photo) }
    } else if let session {
      uploads.start(
        photo.sourceID, fallback: photo.image?.pngData(), session: session, service: photoService)
    }
  }

  func restore(
    photos: [PhotoAttachment],
    pending: [UUID],
    session: CommunitySession?,
    retry: @escaping () -> Void
  ) {
    if let session {
      for id in pending {
        uploads.start(id, fallback: nil, session: session, service: photoService)
      }
    }
    for photo in photos { add(photo, session: session, retry: retry) }
  }

  func retry(photos: [PhotoAttachment], pending: [UUID], session: CommunitySession) {
    for id in pending {
      uploads.retry(id, fallback: nil, session: session, service: photoService)
    }
    for photo in photos {
      uploads.retry(
        photo.sourceID, fallback: photo.image?.pngData(), session: session, service: photoService)
    }
  }

  func apply(_ states: [UUID: EditorPhotoUploads.State]) -> Bool {
    var changed = false
    var previewChanged = false
    let data = uploads.takePreviews()
    var images: [UUID: UIImage] = [:]
    for photo in assets.allObjects {
      photo.presentation.state = states[photo.sourceID]
      if !photo.hasLoadedPreview, let bytes = data[photo.sourceID],
        let image = images[photo.sourceID] ?? PhotoImagePreview.decode(bytes)
      {
        images[photo.sourceID] = image
        photo.setPreview(image)
        photo.hasLoadedPreview = true
        previewChanged = true
      }
      guard case .uploaded(let url) = states[photo.sourceID], !photo.ready || photo.sourceURL != url
      else { continue }
      photo.ready = true
      photo.sourceURL = url
      if !photo.hasLoadedPreview, view != nil { loadPreview(photo) }
      changed = true
    }
    if previewChanged { invalidatePhotos() }
    return changed
  }
}

private extension EditorPhotoCollection {
  private func prepare(_ data: Data, session: CommunitySession) async throws -> PhotoAttachment {
    let id = UUID()
    let content = try await photoService.restore(id, data, session)
    try Task.checkCancellation()
    let photo = PhotoAttachment(id: id, preview: PhotoImagePreview.decode(content.preview))
    if let url = content.uploadedURL {
      photo.sourceURL = url
      photo.ready = true
    }
    return photo
  }

  private func loadPreview(_ photo: PhotoAttachment) {
    let url = photo.sourceURL
    guard !photo.hasLoadedPreview, previewLoads[url] == nil else { return }
    let service = photoService
    previewLoads[url] = Task { [weak self] in
      defer { self?.previewLoads[url] = nil }
      do {
        let data = try await service.preview(url)
        guard !Task.isCancelled, let image = PhotoImagePreview.decode(data) else { return }
        self?.applyPreview(image, for: url)
      } catch {}
    }
  }

  private func loadedPhotoPreviews(in text: NSAttributedString) -> [URL: UIImage] {
    var result: [URL: UIImage] = [:]
    for photo in photos(in: text) where photo.hasLoadedPreview {
      result[photo.sourceURL] = photo.image
      result[PhotoAttachment.localURL(photo.sourceID)] = photo.image
    }
    return result
  }

  private func applyPreview(_ image: UIImage, for url: URL) {
    for photo in assets.allObjects where photo.sourceURL == url {
      photo.setPreview(image)
      photo.hasLoadedPreview = true
    }
    invalidatePhotos()
  }

  private func invalidatePhotos() {
    guard let view, let layout = view.textLayoutManager else { return }
    layout.invalidateLayout(for: layout.documentRange)
    view.setNeedsLayout()
    view.setNeedsDisplay()
  }
}
