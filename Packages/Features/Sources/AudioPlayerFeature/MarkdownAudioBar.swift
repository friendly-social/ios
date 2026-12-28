import CommunityMarkdownService
import SwiftUI

public extension View {
  func markdownAudioAccessory(tabBarHidden: Bool) -> some View {
    modifier(AudioAccessory(tabBarHidden: tabBarHidden))
  }

  func markdownAudioPlayback() -> some View { modifier(MarkdownAudioHost()) }
}

extension EnvironmentValues {
  @Entry package var markdownAudio: MediaPlaybackModel?
}

private struct MarkdownAudioHost: ViewModifier {
  @State private var audio = MediaPlaybackModel()

  func body(content: Content) -> some View {
    content
      .environment(\.markdownAudio, audio)
      .onDisappear { audio.hostDisappeared() }
  }
}

private struct AudioAccessory: ViewModifier {
  @Environment(\.markdownAudio) private var audio
  let tabBarHidden: Bool

  func body(content: Content) -> some View {
    let visible = !tabBarHidden && audio?.track != nil
    if #available(iOS 26.1, *) {
      content.tabViewBottomAccessory(isEnabled: visible) { player() }
    } else {
      content.tabViewBottomAccessory {
        if visible { player() }
      }
    }
  }

  @ViewBuilder
  private func player() -> some View {
    if let audio, let track = audio.track {
      MarkdownAudioBar(audio: audio, track: track)
    }
  }
}

private struct MarkdownAudioBar: View {
  let audio: MediaPlaybackModel
  let track: MarkdownMedia
  @Environment(\.layoutDirection) private var layoutDirection
  @GestureState private var fraction: Double?
  @State private var trackWidth: CGFloat = 0

  var body: some View {
    HStack(spacing: Constants.zero) {
      trackInfo()
        .frame(maxWidth: .infinity, minHeight: Constants.touchTarget, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { trackWidth = $0 }
        .contentShape(.rect)
        .gesture(scrubGesture, isEnabled: audio.duration > 0 && !audio.failed)
        .padding(.horizontal, Constants.spacing)
      playButton()
      closeButton()
    }
    .padding(.leading, Constants.leadingPadding)
    .padding(.trailing, Constants.trailingPadding)
    .buttonStyle(.plain)
    .labelStyle(.iconOnly)
  }
}

private extension MarkdownAudioBar {
  @ViewBuilder
  private func trackInfo() -> some View {
    if audio.failed {
      Text(.mediaPlaybackError).font(.caption).lineLimit(2)
    } else {
      TrackLabel(media: track, audio: audio, fraction: fraction, isAccessory: true)
        .accessibilityRepresentation {
          Text(verbatim: track.displayName)
          if audio.duration > 0 {
            Slider(value: Binding(get: { audio.position }, set: audio.seek), in: 0...audio.duration)
              .accessibilityLabel(.mediaPosition)
          }
        }
    }
  }

  private var scrubGesture: some Gesture {
    DragGesture(minimumDistance: Constants.zero)
      .updating($fraction) { value, state, _ in
        state = progress(at: value.location.x)
      }
      .onEnded { value in audio.seek(to: progress(at: value.location.x) * audio.duration) }
  }

  private func progress(at x: CGFloat) -> Double {
    guard trackWidth > 0 else { return 0 }
    let position = min(1, max(0, x / trackWidth))
    return layoutDirection == .rightToLeft ? 1 - position : position
  }

  private func playButton() -> some View {
    Button { audio.toggle(track) } label: {
      Group {
        if audio.isLoading {
          ProgressView().accessibilityLabel(.mediaPause)
        } else {
          Label(audio.isPlaying ? .mediaPause : .mediaPlay,
                systemImage: audio.isPlaying ? Constants.pause : Constants.play)
        }
      }
      .frame(width: Constants.touchTarget, height: Constants.touchTarget)
      .contentShape(.rect)
    }
  }

  private func closeButton() -> some View {
    Button(action: audio.stop) {
      Label(.mediaClose, systemImage: Constants.close)
        .foregroundStyle(.secondary)
        .frame(width: Constants.touchTarget, height: Constants.touchTarget)
        .contentShape(.rect)
    }
  }
}

private enum Constants {
  static let zero: CGFloat = 0
  static let touchTarget: CGFloat = 44
  static let leadingPadding: CGFloat = 12
  static let trailingPadding: CGFloat = 9
  static let spacing: CGFloat = 8
  static let play = "play.fill"
  static let pause = "pause.fill"
  static let close = "xmark"
}
