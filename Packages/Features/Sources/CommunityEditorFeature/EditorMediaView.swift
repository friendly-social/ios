import CommunityMarkdownFeature
import CommunityMarkdownService
import SwiftUI

struct EditorMediaView: View {
  let media: MarkdownMedia
  let upload: EditorMediaUpload?

  var body: some View {
    if let upload {
      if case let .ready(resolved, _) = upload.phase {
        MarkdownMediaView(media: resolved)
      } else {
        pending(upload)
      }
    } else {
      MarkdownMediaView(media: media)
    }
  }
}

private extension EditorMediaView {
  private func pending(_ upload: EditorMediaUpload) -> some View {
    Group {
      if let image = upload.preview {
        Image(uiImage: image)
          .resizable()
          .scaledToFit()
          .accessibilityHidden(true)
          .overlay(alignment: .top) {
            status(upload)
              .background(.regularMaterial, in: .rect(cornerRadius: Constants.radius))
              .padding(Constants.spacing)
          }
      } else {
        status(upload)
      }
    }
    .font(.subheadline)
    .background(Color(uiColor: .secondarySystemBackground))
    .clipShape(.rect(cornerRadius: Constants.radius))
  }

  private func status(_ upload: EditorMediaUpload) -> some View {
    HStack {
      Image(systemName: upload.file.kind == .video ? Constants.video : Constants.audio)
      VStack(alignment: .leading) {
        if upload.file.kind == .audio && !upload.name.isEmpty {
          Text(verbatim: upload.name).lineLimit(1)
        }
        EditorMediaStatus(upload: upload)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(Constants.padding)
  }
}

struct EditorMediaStatus: View {
  let upload: EditorMediaUpload

  var body: some View {
    switch upload.phase {
    case .preparing:
      ProgressView(.editorMediaPreparing)
    case let .compressing(progress):
      ProgressView(value: progress) { Text(.editorMediaCompressing) }
    case let .uploading(progress):
      ProgressView(value: progress) { Text(.editorMediaUploading) }
    case .tooLarge:
      Text(.editorMediaVideoTooLarge)
    case .failed:
      Button(.editorMediaRetry) { upload.start() }
    case .ready:
      EmptyView()
    }
  }
}

private enum Constants {
  static let spacing: CGFloat = 4
  static let padding: CGFloat = 12
  static let radius: CGFloat = 12
  static let video = "video"
  static let audio = "waveform"
}
