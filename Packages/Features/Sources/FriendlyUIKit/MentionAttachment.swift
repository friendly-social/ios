import CoreText
import Foundation
import SwiftUI

public struct MentionAttachment {
  private let name: AttributedString
  private let font: Font
  private let size: CGSize
  private let baselineOffset: CGFloat
  private let highlighted: Bool

  public init(_ name: AttributedString, highlighted: Bool, font: Font, context: Font.Context) {
    self.name = name
    self.highlighted = highlighted
    self.font = font
    let metrics = font.resolve(in: context).ctFont
    let label = NSAttributedString(string: String(name.characters), attributes: [.font: metrics])
    let measured = label.size()
    size = CGSize(width: measured.width + CTFontGetSize(metrics), height: measured.height)
    baselineOffset = -CTFontGetDescent(metrics)
  }

  public var width: CGFloat { size.width }

  public var text: Text {
    let image = Image(size: size, label: Text(name)) { context in
      let bounds = CGRect(origin: .zero, size: size)
      let rect = bounds.insetBy(dx: Constants.inset, dy: Constants.inset)
      let pill = RoundedRectangle(cornerRadius: Constants.cornerRadius).path(in: rect)
      context.fill(pill, with: .color(highlighted ? Constants.highlight : Constants.neutral))
      let label = Text(name).font(font).foregroundStyle(highlighted ? Color.white : .primary)
      context.draw(label, at: CGPoint(x: size.width / 2, y: 0), anchor: .top)
    }.renderingMode(.original)
    return Text(image).baselineOffset(baselineOffset)
  }
}

private enum Constants {
  static let inset: CGFloat = 0.5
  static let cornerRadius: CGFloat = 6
  static let highlight = Color(red: 0.29, green: 0.33, blue: 0.72)
  static let neutral = Color(uiColor: .tertiarySystemFill)
}
