import SwiftUI

struct MentionTarget: TextAttribute, Equatable {
  let id: String
  let label: String
  let link: URL?
}

struct MentionHitTargets: View {
  let layouts: [Text.LayoutKey.AnchoredLayout]
  let open: (MentionTarget) -> Void
  @State private var targets: [TargetFrame] = []

  var body: some View {
    Color.clear
      .allowsHitTesting(false)
      .onGeometryChange(for: [TargetFrame].self) { [anchoredFrames] proxy in
        anchoredFrames.map { anchor, item in
          let origin = proxy[anchor]
          let frame = item.frame.offsetBy(dx: origin.x, dy: origin.y)
          return TargetFrame(target: item.target, frame: frame)
        }
      } action: { targets = $0 }
      .overlay(alignment: .topLeading) {
        ForEach(targets.indices, id: \.self) { index in
          let item = targets[index]
          Button { open(item.target) } label: {
            Color.clear.contentShape(.rect)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(Text(verbatim: item.target.label))
          .frame(width: item.frame.width, height: item.frame.height)
          .offset(x: item.frame.minX, y: item.frame.minY)
        }
      }
  }
}

private extension MentionHitTargets {
  private struct TargetFrame: Equatable {
    let target: MentionTarget
    let frame: CGRect
  }

  private var anchoredFrames: [(Anchor<CGPoint>, TargetFrame)] {
    layouts.flatMap { anchored in
      anchored.layout.flatMap { line in
        line.compactMap { run -> (Anchor<CGPoint>, TargetFrame)? in
          guard let target = run[MentionTarget.self] else { return nil }
          return (anchored.origin, TargetFrame(target: target, frame: run.typographicBounds.rect))
        }
      }
    }
  }
}
