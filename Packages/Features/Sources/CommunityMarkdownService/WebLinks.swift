import Foundation

public enum WebLinks {
  static func matches(in text: String) -> [(url: URL, range: NSRange)] {
    let range = NSRange(text.startIndex..., in: text)
    return Constants.detector?.matches(in: text, range: range).compactMap { match in
      guard let url = allowedURL(from: match.url) else { return nil }
      return (url, match.range)
    } ?? []
  }

  public static func allowedURL(from value: Any?) -> URL? {
    let url = value as? URL ?? (value as? String).flatMap(URL.init(string:))
    guard let url,
          Constants.schemes.contains(url.scheme?.lowercased() ?? ""),
          let host = url.host(), !host.isEmpty else { return nil }
    return url
  }

  public static func normalizedURL(from input: String) -> URL? {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let range = NSRange(value.startIndex..., in: value)
    let detected = matches(in: value)
    guard !value.isEmpty, !value.contains(where: \.isWhitespace),
          detected.count == 1, detected[0].range == range else { return nil }
    let address = value.contains("://") ? value : "https://\(value)"
    guard let url = allowedURL(from: address),
          url.user == nil, url.password == nil,
          url.host()?.contains(".") == true else { return nil }
    return url
  }
}

private enum Constants {
  static let schemes: Set<String> = ["http", "https"]
  static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
}
