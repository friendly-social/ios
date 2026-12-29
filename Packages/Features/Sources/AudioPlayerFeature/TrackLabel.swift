import CommunityMarkdownService
import SwiftUI

struct TrackLabel: View {
  @Environment(\.layoutDirection) private var layoutDirection
  let media: MarkdownMedia
  let audio: MediaPlaybackModel?
  let fraction: Double?
  let isAccessory: Bool

  var body: some View {
    VStack(spacing: Constants.lineSpacing) {
      HStack(spacing: Constants.timeSpacing) {
        Text(verbatim: title)
          .font(.subheadline.weight(isAccessory ? .semibold : .medium))
          .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
        if let audio, audio.duration > 0 { timeLabel(audio) }
      }
      if let audio, audio.duration > 0 { timeline(audio) }
    }
    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
  }
}

private extension TrackLabel {
  private func timeline(_ audio: MediaPlaybackModel) -> some View {
    TimelineView(.animation(paused: !audio.isAdvancing || fraction != nil)) { _ in
      let progress = fraction ?? playbackProgress
      Capsule()
        .fill(.quaternary)
        .frame(height: fraction == nil ? Constants.trackHeight : Constants.scrubbingHeight)
        .overlay(alignment: .leading) {
          Capsule().fill(.tint).scaleEffect(
            x: progress, anchor: layoutDirection == .rightToLeft ? .trailing : .leading)
        }
    }
    .accessibilityHidden(true)
  }

  private var playbackProgress: Double {
    guard let audio, audio.duration > 0 else { return 0 }
    return min(1, max(0, audio.position / audio.duration))
  }

  private var title: String {
    let name = media.displayName
    guard name == media.url.lastPathComponent, !media.url.pathExtension.isEmpty else { return name }
    return media.url.deletingPathExtension().lastPathComponent
  }

  private func timeLabel(_ audio: MediaPlaybackModel) -> some View {
    let time = isAccessory ? max(0, audio.duration - audio.position) : audio.duration
    let seconds = fraction.map { $0 * audio.duration } ?? time
    let rounded = seconds.rounded()
    let prefix = isAccessory && fraction == nil && rounded > 0 ? "−" : ""
    let duration = Duration.seconds(rounded).formatted(.time(pattern: .minuteSecond))
    return Text(verbatim: prefix + duration)
      .font(.caption.monospacedDigit())
      .foregroundStyle(.secondary)
  }
}

private enum Constants {
  static let trackHeight: CGFloat = 2
  static let scrubbingHeight: CGFloat = 4
  static let lineSpacing: CGFloat = 5
  static let timeSpacing: CGFloat = 8
}
