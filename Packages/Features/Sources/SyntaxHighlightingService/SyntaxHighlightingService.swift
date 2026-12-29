import Dependencies
import DependenciesMacros
import Foundation

@DependencyClient
public struct SyntaxHighlightingService: Sendable {
  public var highlight: @Sendable (
    _ source: String,
    _ language: String
  ) async -> AttributedString? = { _, _ in nil }
}

extension SyntaxHighlightingService: TestDependencyKey {
  public static let testValue = Self(highlight: { _, _ in nil })
}
