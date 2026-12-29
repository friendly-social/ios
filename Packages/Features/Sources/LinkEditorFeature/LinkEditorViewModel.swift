import CommunityMarkdownService
import Foundation
import Observation

@MainActor @Observable
public final class LinkEditorViewModel {
  public enum AddressKind { case website, hyperlink }

  private let original: String
  private let kind: AddressKind
  private let limit: Int?
  private let context: String?
  private let onApply: (URL?) -> Void
  private(set) var address: String

  public init(
    address: String,
    limit: Int? = nil,
    kind: AddressKind = .website,
    context: String? = nil,
    onApply: @escaping (URL?) -> Void
  ) {
    self.original = address
    self.address = address
    self.kind = kind
    self.limit = limit
    self.context = context
    self.onApply = onApply
  }

  var originalURL: URL? { resolvedURL(from: original) }
  var canRemove: Bool { !original.isEmpty }
  var canApply: Bool { failure == nil && normalizedURL != nil }
  var contextMessage: String? { failure == nil ? context : nil }
  var message: LocalizedStringResource {
    switch failure {
    case .invalid: .linkEditorInvalid
    case let .tooLong(limit): .linkEditorTooLong(limit)
    case nil: .linkEditorHint
    }
  }

  func updateAddress(_ value: String) {
    address = value.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func apply() {
    guard canApply, let url = normalizedURL else { return }
    onApply(url)
  }

  func remove() { onApply(nil) }
}

private extension LinkEditorViewModel {
  private enum Failure { case invalid, tooLong(Int) }

  private var normalizedURL: URL? { resolvedURL(from: address) }

  private func resolvedURL(from value: String) -> URL? {
    switch kind {
    case .website: WebLinks.normalizedURL(from: value)
    case .hyperlink: WebLinks.allowedURL(from: value) ?? WebLinks.normalizedURL(from: value)
    }
  }

  private var failure: Failure? {
    if let limit, address.utf16.count > limit { return .tooLong(limit) }
    if let limit, let url = normalizedURL, url.absoluteString.utf16.count > limit {
      return .tooLong(limit)
    }
    return address.isEmpty || normalizedURL != nil ? nil : .invalid
  }
}
