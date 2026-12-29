import CommunityMarkdownService
import SwiftUI

package struct InlineAudioView: View {
  private let media: MarkdownMedia
  @Environment(\.markdownAudio) private var audio

  package init(media: MarkdownMedia) {
    self.media = media
  }

  package var body: some View {
    let current = audio?.track?.url == media.url
    let playing = current && audio?.isPlaying == true
    Button { audio?.toggle(media) } label: {
      HStack(spacing: Constants.spacing) {
        if current && audio?.isLoading == true {
          ProgressView().frame(width: Constants.iconWidth)
        } else {
          Image(systemName: playing ? Constants.pause : Constants.play)
            .font(.body.weight(.medium))
            .frame(width: Constants.iconWidth)
        }
        TrackLabel(media: media, audio: current ? audio : nil, fraction: nil, isAccessory: false)
      }
      .frame(maxWidth: .infinity, minHeight: Constants.height, alignment: .leading)
      .padding(.leading, Constants.leadingPadding)
      .padding(.trailing, Constants.trailingPadding)
      .background(Constants.background, in: .rect(cornerRadius: Constants.cornerRadius))
      .contentShape(.rect(cornerRadius: Constants.cornerRadius))
    }
    .buttonStyle(.plain)
    .accessibilityHint(playing ? .mediaPause : .mediaPlay)
  }
}

private enum Constants {
  static let spacing: CGFloat = 10
  static let iconWidth: CGFloat = 22
  static let height: CGFloat = 50
  static let leadingPadding: CGFloat = 12
  static let trailingPadding: CGFloat = 14
  static let cornerRadius: CGFloat = 12
  static let background = Color(uiColor: .secondarySystemBackground)
  static let play = "play.fill"
  static let pause = "pause.fill"
}
