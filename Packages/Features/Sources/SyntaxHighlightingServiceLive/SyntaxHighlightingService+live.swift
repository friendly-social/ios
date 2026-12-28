import Dependencies
import SyntaxHighlightingService

extension SyntaxHighlightingService: DependencyKey {
  public static let liveValue: Self = {
    let highlighter = SyntaxHighlightingServiceLive()
    return .init(highlight: { await highlighter.highlight($0, language: $1) })
  }()
}
