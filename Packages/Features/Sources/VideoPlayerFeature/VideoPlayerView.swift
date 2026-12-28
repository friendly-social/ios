import AudioPlayerFeature
import CommunityMarkdownService
import Dependencies
import SwiftUI
import VideoThumbnailService

extension EnvironmentValues {
  @Entry public var openMarkdownVideoPost: (@MainActor (URL) -> Void)?
  @Entry public var requestedMarkdownVideo: Binding<URL?>?
}

package struct VideoPlayerView: View {
  private let media: MarkdownMedia

  package init(media: MarkdownMedia) {
    self.media = media
  }
  @Environment(\.openMarkdownVideoPost) private var openPost
  @Environment(\.markdownAudio) private var audio
  @Environment(\.requestedMarkdownVideo) private var request
  @State private var videoID = UUID()
  @Dependency(VideoThumbnailService.self) private var thumbnails
  @State private var thumbnail: (url: URL, image: CGImage)?
  @State private var playback: Playback?

  private enum Playback {
    case native(InlineVideoSession)
    case youtube(YoutubeVideoSession)
  }

  package var body: some View {
    videoView()
      .onChange(of: request?.wrappedValue, initial: true) {
        if openPost == nil, media.kind != .audio, request?.wrappedValue == media.url {
          request?.wrappedValue = nil
          startVideo()
        }
      }
      .onChange(of: audio?.activeVideo) {
        if audio?.activeVideo != videoID { playback = nil }
      }
      .onChange(of: media.url) {
        playback = nil
        videoID = UUID()
      }
  }
}

private extension VideoPlayerView {
  @ViewBuilder
  private func videoView() -> some View {
    switch playback {
    case let .youtube(session):
      YoutubeEmbedView(session: session)
        .id(ObjectIdentifier(session))
        .frame(minHeight: Constants.youtubeMinimumHeight)
        .aspectRatio(Constants.ratio, contentMode: .fit)
    case let .native(session):
      InlineVideoPlayerView(session: session, fallbackRatio: previewRatio(previewImage))
        .id(ObjectIdentifier(session))
    case nil:
      playButton(previewImage)
    }
  }

  private var previewImage: CGImage? {
    guard media.kind == .video else { return nil }
    if let thumbnail, thumbnail.url == media.url { return thumbnail.image }
    return thumbnails.cachedThumbnail(url: media.url)
  }

  private func previewRatio(_ image: CGImage?) -> CGFloat {
    guard media.kind == .video else { return Constants.ratio }
    if let image { return CGFloat(image.width) / CGFloat(image.height) }
    return thumbnails.cachedAspectRatio(url: media.url) ?? Constants.ratio
  }

  private func playButton(_ image: CGImage?) -> some View {
    Button(action: startVideo) {
      Rectangle().fill(.quaternary)
        .aspectRatio(previewRatio(image), contentMode: .fit)
        .overlay { cover(image) }
        .overlay {
          Image(systemName: Constants.play)
            .font(.title3.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: Constants.playSize, height: Constants.playSize)
            .glassEffect(.regular.tint(Constants.playTint), in: .circle)
        }
        .clipShape(.rect(cornerRadius: Constants.radius))
        .contentShape(.rect(cornerRadius: Constants.radius))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(.mediaPlayVideo)
    .task(id: media.url) { await loadThumbnail() }
  }

  @ViewBuilder
  private func cover(_ image: CGImage?) -> some View {
    if case let .youtube(id) = media.kind {
      AsyncImage(url: URL(string: "https://i.ytimg.com/vi/\(id)/hqdefault.jpg")) { image in
        // YouTube's 4:3 thumbnail includes letterboxing around the 16:9 frame.
        image.resizable().scaledToFill()
      } placeholder: { Color.clear }
    } else if let image {
      Image(decorative: image, scale: 1).resizable().scaledToFit()
    } else {
      VStack {
        Spacer()
        Text(verbatim: media.displayName).font(.caption).lineLimit(1).padding()
      }
    }
  }

  private func loadThumbnail() async {
    guard media.kind == .video, thumbnail?.url != media.url else { return }
    guard let image = await thumbnails.thumbnail(url: media.url), !Task.isCancelled else { return }
    thumbnail = (media.url, image)
  }

  private func startVideo() {
    if let openPost {
      openPost(media.url)
      return
    }
    switch media.kind {
    case .video:
      let session = InlineVideoSession(url: media.url, id: videoID, owner: audio)
      playback = .native(session)
      session.play()
    case let .youtube(id):
      let session = YoutubeVideoSession(id: videoID, owner: audio)
      playback = .youtube(session)
      session.play(id)
    case .audio:
      break
    }
  }
}

private enum Constants {
  static let playSize: CGFloat = 48
  static let playTint = Color.black.opacity(0.28)
  static let play = "play.fill"
  static let radius: CGFloat = 12
  static let ratio: CGFloat = 16 / 9
  static let youtubeMinimumHeight: CGFloat = 200
}
