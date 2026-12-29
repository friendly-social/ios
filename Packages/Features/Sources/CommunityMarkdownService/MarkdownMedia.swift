import CoreGraphics
import Foundation

public struct MarkdownMedia: Sendable, Equatable {
  public enum Kind: Sendable, Equatable { case audio, video, youtube(String) }

  public let url: URL
  public let kind: Kind
  public let label: String
  package let poster: URL?
  package let videoSize: CGSize?

  init(url: URL, kind: Kind, label: String, poster: URL? = nil, videoSize: CGSize? = nil) {
    self.url = url
    self.kind = kind
    self.label = label
    self.poster = poster
    self.videoSize = videoSize
  }

  public var displayName: String {
    let name = label.removingPercentEncoding ?? label
    return name.isEmpty ? url.host ?? url.absoluteString : name
  }

  public enum Attachment: String, Sendable, Identifiable {
    case audio, video
    public var id: Self { self }

    public func markdown(for input: String, poster: URL? = nil, size: CGSize? = nil) -> String? {
      guard let url = MarkdownMedia.remoteURL(input) else { return nil }
      if self == .video, let id = MarkdownMedia.youtubeID(url) { return "<https://youtu.be/\(id)>" }
      var attributes = "src=\"\(escaped(url))\""
      if self == .video, let poster, MarkdownMedia.remoteURL(poster.absoluteString) != nil {
        attributes += " poster=\"\(escaped(poster))\""
      }
      if self == .video, let size, size.width.isFinite, size.height.isFinite,
        (1...16384).contains(size.width), (1...16384).contains(size.height) {
        attributes += " width=\"\(Int(size.width))\" height=\"\(Int(size.height))\""
      }
      return "<\(rawValue) \(attributes) controls></\(rawValue)>"
    }

    private func escaped(_ url: URL) -> String {
      url.absoluteString.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "\"", with: "&quot;")
    }
  }

  package static func html(_ source: String) -> Self? {
    let tag = source.trimmingCharacters(in: .whitespacesAndNewlines)
    return parsedTag(tag[...])?.media
  }

  package static func sources(in html: Substring) -> [(media: Self, range: Range<String.Index>)] {
    var results: [(Self, Range<String.Index>)] = []
    var literal: String?
    for token in html.matches(of: Constants.htmlToken) {
      let tag = token.0
      if let closing = literal {
        if tag.lowercased() == closing { literal = nil }
      } else if let opening = tag.prefixMatch(of: Constants.literalTag) {
        literal = "</" + opening.1.lowercased() + ">"
      } else if let parsed = parsedTag(tag) {
        results.append(parsed)
      }
    }
    return results
  }

  static func youtube(in content: [MarkdownDocument.Inline]) -> Self? {
    guard content.count == 1, case let .text(text) = content[0].kind,
          text.runs.count == 1, let run = text.runs.first,
          (run.inlinePresentationIntent ?? []).isEmpty, let url = run.link,
          let id = youtubeID(url) else { return nil }
    return Self(url: url, kind: .youtube(id), label: String(text.characters))
  }
}

private extension MarkdownMedia {
  private static func parsedTag(_ tag: Substring) -> (media: Self, range: Range<String.Index>)? {
    guard let opening = tag.prefixMatch(of: /<(audio|video)(?=[\s\/>])/.ignoresCase()) else {
      return nil
    }
    let kind = String(opening.1).lowercased()
    var rest = tag[opening.range.upperBound...]
    var address: Range<String.Index>?
    var fields: [String: String] = [:]
    while let attribute = rest.prefixMatch(of: Constants.attribute) {
      let key = attribute.1.lowercased()
      if let value = attribute.2 ?? attribute.3 ?? attribute.4 {
        guard fields[key] == nil else { return nil }
        if key == "src" { address = value.startIndex..<value.endIndex }
        fields[key] = String(value).replacingOccurrences(of: "&amp;", with: "&")
      }
      rest = rest[attribute.range.upperBound...]
    }
    let end = rest.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let suffix = end.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
    guard end == "/>" || (end.hasPrefix(">") && (suffix.isEmpty || suffix == "</\(kind)>")),
          let address, let src = fields["src"], let url = attachmentURL(src)
    else { return nil }
    return (mediaTag(kind: kind, url: url, fields: fields), address)
  }

  private static func mediaTag(kind: String, url: URL, fields: [String: String]) -> Self {
    let label = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
      .first(where: { $0.name == "name" })?.value
    return Self(
      url: url, kind: kind == "audio" ? .audio : .video,
      label: url.host == "api.getfriend.ly" ? label ?? kind : url.lastPathComponent,
      poster: kind == "video" ? fields["poster"].flatMap(remoteURL) : nil,
      videoSize: kind == "video" ? dimensions(fields) : nil)
  }

  private static func dimensions(_ fields: [String: String]) -> CGSize? {
    guard let width = fields["width"].flatMap(Int.init),
      let height = fields["height"].flatMap(Int.init),
      (1...16384).contains(width), (1...16384).contains(height),
      (0.1...10).contains(Double(width) / Double(height)) else { return nil }
    return CGSize(width: width, height: height)
  }

  private static func attachmentURL(_ value: String) -> URL? {
    if let url = URL(string: value), url.scheme == "friendly-media",
      let host = url.host, UUID(uuidString: host) != nil { return url }
    return remoteURL(value)
  }

  private static func remoteURL(_ input: String) -> URL? {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let url = URL(string: value), MarkdownCodec.isAllowedLink(url),
          url.host?.isEmpty == false, url.user == nil, url.password == nil else { return nil }
    return url
  }
}

package extension MarkdownMedia {
  static func youtubeID(_ url: URL) -> String? {
    guard url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
          let host = url.host?.lowercased() else { return nil }
    let parts = url.path.split(separator: "/")
    let id: String?
    switch host {
    case "youtu.be": id = parts.count == 1 ? String(parts[0]) : nil
    case "youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com",
         "youtube-nocookie.com", "www.youtube-nocookie.com":
      if parts == ["watch"] {
        id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
          .queryItems?.first { $0.name == "v" }?.value
      } else {
        id = parts.count == 2 && ["shorts", "short", "live", "embed"].contains(parts[0])
          ? String(parts[1]) : nil
      }
    default: return nil
    }
    guard let id, id.wholeMatch(of: /[a-zA-Z0-9_-]{11}/) != nil else { return nil }
    return id
  }
}

private enum Constants {
  // Consume whole tags so a quoted attribute or comment cannot introduce another element.
  static var htmlToken: Regex<Substring> {
    /<!--[\s\S]*?(?:-->|$)|<\/?[a-zA-Z](?:[^<>"']|"[^"]*"|'[^']*')*>/
  }

  static var literalTag: Regex<(Substring, Substring)> {
    /<(pre|code|script|style|textarea)(?=[\s>])/.ignoresCase()
  }

  static var attribute: Regex<(Substring, Substring, Substring?, Substring?, Substring?)> {
    /\s+([a-zA-Z_:][a-zA-Z0-9_.:-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/
  }
}
