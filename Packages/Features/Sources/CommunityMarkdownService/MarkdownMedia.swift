import Foundation

public struct MarkdownMedia: Sendable, Equatable {
  public enum Kind: Sendable, Equatable { case audio, video, youtube(String) }

  public let url: URL
  public let kind: Kind
  public let label: String

  public var displayName: String {
    let name = label.removingPercentEncoding ?? label
    return name.isEmpty ? url.host ?? url.absoluteString : name
  }

  public enum Attachment: String, Sendable, Identifiable {
    case audio, video
    public var id: Self { self }

    public func markdown(for input: String) -> String? {
      guard let url = MarkdownMedia.remoteURL(input) else { return nil }
      if self == .video, let id = MarkdownMedia.youtubeID(url) { return "<https://youtu.be/\(id)>" }
      let value = url.absoluteString.replacingOccurrences(of: "&", with: "&amp;")
        .replacingOccurrences(of: "\"", with: "&quot;")
      return "<\(rawValue) src=\"\(value)\" controls></\(rawValue)>"
    }
  }

  package static func html(_ source: String) -> Self? {
    let tag = source.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let opening = tag.prefixMatch(of: /^<(audio|video)(?=[\s\/>])/.ignoresCase()) else {
      return nil
    }
    let kind = String(opening.1).lowercased()
    var rest = tag[opening.range.upperBound...]
    var src: String?
    while let attribute = rest.prefixMatch(of: Constants.attribute) {
      if attribute.1.lowercased() == "src" {
        guard src == nil else { return nil }
        src = (attribute.2 ?? attribute.3 ?? attribute.4).map(String.init)
      }
      rest = rest[attribute.range.upperBound...]
    }
    let end = rest.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let suffix = end.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
    guard end == "/>" || (end.hasPrefix(">") && (suffix.isEmpty || suffix == "</\(kind)>")),
          let src, let url = remoteURL(src.replacingOccurrences(of: "&amp;", with: "&"))
    else { return nil }
    return Self(url: url, kind: kind == "audio" ? .audio : .video, label: url.lastPathComponent)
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
  static var attribute: Regex<(Substring, Substring, Substring?, Substring?, Substring?)> {
    /\s+([a-zA-Z_:][a-zA-Z0-9_.:-]*)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+)))?/
  }
}
