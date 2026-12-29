import AVKit
import Combine
import SwiftUI

struct InlineVideoPlayerView: View {
  let session: InlineVideoSession
  let fallbackRatio: CGFloat
  @State private var ratio: CGFloat?

  var body: some View {
    Color.clear
      .aspectRatio(ratio ?? fallbackRatio, contentMode: .fit)
      .overlay { PlayerControllerView(session: session) }
      .onReceive(session.item.publisher(for: \.presentationSize).removeDuplicates()) { size in
        if let value = size.videoAspectRatio { ratio = value }
      }
  }
}

private struct PlayerControllerView: UIViewControllerRepresentable {
  let session: InlineVideoSession

  func makeCoordinator() -> InlineVideoSession { session }

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    context.coordinator.attach()
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {}

  static func dismantleUIViewController(
    _ controller: AVPlayerViewController, coordinator: InlineVideoSession
  ) {
    coordinator.detach()
  }
}

extension CGSize {
  var videoAspectRatio: CGFloat? {
    guard width > 0, height > 0 else { return nil }
    let ratio = width / height
    return ratio.isFinite && ratio > 0 ? ratio : nil
  }
}
