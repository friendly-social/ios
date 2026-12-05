import CommunityMarkdownService
import Foundation
import Observation

@MainActor @Observable
public final class LinkEditorViewModel {
  private let original: String
  private let context: String?
  private let onApply: (URL?) -> Void
  private(set) var address: String

  public init(
    address: String,
    context: String? = nil,
    onApply: @escaping (URL?) -> Void
  ) {
    self.original = address
    self.address = address
    self.context = context
    self.onApply = onApply
  }

  var originalURL: URL? { resolvedURL(from: original) }
  var canRemove: Bool { !original.isEmpty }
  var canApply: Bool { normalizedURL != nil }
  var contextMessage: String? { hasInvalidAddress ? nil : context }
  var message: LocalizedStringResource {
    hasInvalidAddress ? .linkEditorInvalid : .linkEditorHint
  }

  func updateAddress(_ value: String) {
    address = value.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func apply() {
    guard let url = normalizedURL else { return }
    onApply(url)
  }

  func remove() { onApply(nil) }
}

private extension LinkEditorViewModel {
  private var normalizedURL: URL? { resolvedURL(from: address) }

  private var hasInvalidAddress: Bool { !address.isEmpty && !canApply }

  private func resolvedURL(from value: String) -> URL? {
    WebLinks.allowedURL(from: value) ?? WebLinks.normalizedURL(from: value)
  }
}
