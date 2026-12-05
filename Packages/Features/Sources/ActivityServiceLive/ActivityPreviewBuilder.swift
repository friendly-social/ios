import ActivityService

struct ActivityPreviewBuilder {
  private(set) var parts: [ActivityEvent.PreviewPart] = []
  static let limit = 240
  private var remaining = Self.limit
  private var pendingSpace = false

  var isFull: Bool { remaining == 0 }

  mutating func append(_ text: String, style: ActivityEvent.PreviewPart.Style) {
    guard !isFull else { return }
    var value = ""
    var budget = remaining
    for character in text {
      if character.isWhitespace {
        pendingSpace = !parts.isEmpty || !value.isEmpty
        continue
      }
      if pendingSpace {
        value.append(" ")
        budget -= 1
        pendingSpace = false
      }
      value.append(character)
      budget -= 1
      if budget < 0 { break }
    }
    if style != .plain, budget < 0 {
      appendPart(Constants.ellipsis, style: .plain)
      remaining = 0
      return
    }
    var visible = value.prefix(remaining)
    remaining -= visible.count
    if style != .plain, visible.first == " " {
      appendPart(" ", style: .plain)
      visible = visible.dropFirst()
    }
    if !visible.isEmpty { appendPart(String(visible), style: style) }
  }
}

private extension ActivityPreviewBuilder {
  private mutating func appendPart(_ value: String, style: ActivityEvent.PreviewPart.Style) {
    if style == .plain, let last = parts.last, last.style == .plain {
      parts[parts.count - 1] = .init(text: last.text + value)
    } else {
      parts.append(.init(text: value, style: style))
    }
  }
}

private enum Constants {
  static let ellipsis = "…"
}
