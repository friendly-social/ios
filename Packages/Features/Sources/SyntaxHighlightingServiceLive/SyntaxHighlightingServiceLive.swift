import Foundation
import SwiftHighlight

actor SyntaxHighlightingServiceLive {
  private struct Key: Hashable {
    let source: String
    let language: String
  }

  private var cache: [Key: AttributedString] = [:]
  private var order: [Key] = []

  func highlight(_ source: String, language: String) -> AttributedString? {
    guard !Task.isCancelled, !source.isEmpty, source.utf16.count <= Constants.limit else {
      return nil
    }
    let key = Key(source: source, language: language.lowercased())
    if let cached = cache[key], String(cached.characters).utf8.elementsEqual(source.utf8) {
      return cached
    }
    guard let grammar = LanguageRegistry.shared.language(named: key.language) else { return nil }
    let result = grammar.highlight(source).attributedString(theme: .xcode)
    guard !Task.isCancelled, String(result.characters).utf8.elementsEqual(source.utf8) else {
      return nil
    }
    if cache[key] == nil { order.append(key) }
    if order.count > Constants.capacity { cache.removeValue(forKey: order.removeFirst()) }
    cache[key] = result
    return result
  }
}

private enum Constants {
  static let limit = 10_240
  static let capacity = 32
}
