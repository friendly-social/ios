import CommunityMarkdownService
import ImageService
import NukeUI
import PhotoViewerFeature
import SwiftUI

struct MarkdownPhotoGallery: View {
  private let photos: [MarkdownDocument.Photo]
  private let selectedID: UUID
  private let image: UIImage
  private let sourceFrames: [UUID: CGRect]
  @State private var currentID: UUID
  private let onPageChange: (UUID) -> Void
  private let onClose: () -> Void

  init(
    photos: [MarkdownDocument.Photo],
    selectedID: UUID,
    image: UIImage,
    sourceFrames: [UUID: CGRect],
    onPageChange: @escaping (UUID) -> Void,
    onClose: @escaping () -> Void
  ) {
    self.onPageChange = onPageChange
    self.onClose = onClose
    self.photos = photos
    self.selectedID = selectedID
    self.image = image
    self.sourceFrames = sourceFrames
    _currentID = State(initialValue: selectedID)
  }

  var body: some View {
    if photos.count == 1, let photo = photos.first {
      page(photo)
    } else {
      TabView(selection: $currentID) {
        ForEach(photos) { photo in
          page(photo).tag(photo.id)
        }
      }
      .tabViewStyle(.page(indexDisplayMode: .always))
      .ignoresSafeArea()
      .onChange(of: currentID) { onPageChange(currentID) }
      .galleryChrome(currentID: currentID, fallback: onClose)
      .statusBarHidden()
      .preferredColorScheme(.dark)
      .presentationBackground(.clear)
    }
  }
}

private extension MarkdownPhotoGallery {
  @ViewBuilder
  private func page(_ photo: MarkdownDocument.Photo) -> some View {
    let label = photo.alt.isEmpty ? Text(.markdownImage) : Text(verbatim: photo.alt)
    if photo.id == selectedID {
      PhotoViewer(
        image: image,
        imageLabel: label,
        sourceFrame: sourceFrames[selectedID] ?? .zero,
        pageID: photos.count > 1 ? photo.id : nil,
        onClose: onClose
      )
    } else {
      LazyImage(url: photo.url) { state in
        if let svg = state.imageContainer?.userInfo[.init(SVGImage.metadataKey)] as? SVGImage {
          SVGWebView(data: svg.data)
            .background(.black)
            .accessibilityLabel(label)
        } else if let loaded = state.imageContainer?.image {
          PhotoViewer(
            image: loaded,
            imageLabel: label,
            sourceFrame: sourceFrames[photo.id] ?? sourceFrames[selectedID] ?? .zero,
            animateOpening: false,
            pageID: photo.id,
            onClose: onClose
          )
        } else {
          placeholder(failed: state.error != nil)
        }
      }
    }
  }

  private func placeholder(failed: Bool) -> some View {
    Color.black
      .overlay {
        if failed {
          Text(.markdownImageUnavailable)
        } else {
          ProgressView()
        }
      }
  }
}
