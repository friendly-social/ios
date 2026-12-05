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
}

private enum Constants {
  static let schemes: Set<String> = ["http", "https"]
  static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
}
