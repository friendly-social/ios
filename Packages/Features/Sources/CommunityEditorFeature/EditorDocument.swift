import CommunityMarkdownService
import Foundation
import Markdown

@MainActor final class EditorDocument {
  let source: String
  private(set) lazy var markup = Document(parsing: source, options: [.disableSmartOpts])
  private(set) lazy var references = CommunityEntityReferences(document: markup)
  var entityIDs: Set<String> { references.ids }
  private(set) lazy var pending = Self.pendingImages(in: markup)

  private(set) lazy var pendingMedia: [(file: EditorMediaFile, range: NSRange)] = {
    guard source.localizedCaseInsensitiveContains(EditorMediaFile.prefix) else { return [] }
    let lines = source.utf8.split(separator: 10, omittingEmptySubsequences: false)
    return mediaRanges(in: markup, lines: lines)
  }()

  init(_ source: String) {
    self.source = source
  }

  func resolvingPhotos(
    _ states: [UUID: EditorPhotoUploads.State],
    selection: inout NSRange?,
    adjustPrompt: (NSRange, Int) -> Void
  ) -> String? {
    guard !pending.isEmpty else { return nil }
    let text = NSMutableString(string: source)
    let lines = source.utf8.split(separator: 10, omittingEmptySubsequences: false)
    var changed = false
    for image in pending.reversed() {
      guard let id = image.id, case let .uploaded(url) = states[id],
            let range = image.destination(in: source, lines: lines) else { continue }
      let replacement = PhotoMarkdownCodec.destination(url)
      if let current = selection {
        selection = Self.adjust(current, replacing: range, length: replacement.utf16.count)
      }
      adjustPrompt(range, replacement.utf16.count)
      text.replaceCharacters(in: range, with: replacement)
      changed = true
    }
    return changed ? text as String : nil
  }

  struct PendingImage {
    let id: UUID?
    let value: String
    let range: SourceRange?
  }
}

private extension EditorDocument {
  private func mediaRanges(
    in node: any Markup, lines: [Substring.UTF8View]
  ) -> [(EditorMediaFile, NSRange)] {
    if node is HTMLBlock || node is InlineHTML {
      guard let range = node.range?.bounds(in: source, lines: lines),
        let media = MarkdownMedia.html(String(source[range])),
        let file = EditorMediaFile(media),
        let address = source.range(
          of: media.url.absoluteString, options: .caseInsensitive, range: range)
      else { return [] }
      return [(file, NSRange(address, in: source))]
    }
    return node.children.flatMap { mediaRanges(in: $0, lines: lines) }
  }

  private static func pendingImages(in node: any Markup) -> [PendingImage] {
    if let image = node as? Markdown.Image, let value = image.source,
       let url = URL(string: value), PhotoAttachment.isLocalSource(url) {
      return [.init(id: PhotoAttachment.localID(url), value: value, range: image.range)]
    }
    return node.children.flatMap { pendingImages(in: $0) }
  }

}

extension EditorDocument {
  static func adjust(_ selection: NSRange, replacing range: NSRange, length: Int) -> NSRange {
    func offset(_ index: Int) -> Int {
      if index <= range.location { return index }
      if index < NSMaxRange(range) { return range.location + min(length, index - range.location) }
      return index + length - range.length
    }
    let start = offset(selection.location)
    return NSRange(location: start, length: offset(NSMaxRange(selection)) - start)
  }
}

private extension EditorDocument.PendingImage {
  func destination(in source: String, lines: [Substring.UTF8View]) -> NSRange? {
    guard let range, let bounds = range.bounds(in: source, lines: lines),
      let match = source.range(of: "](" + value + ")", options: .backwards, range: bounds)
    else { return nil }
    let lower = source.index(match.lowerBound, offsetBy: 2)
    return NSRange(lower..<source.index(before: match.upperBound), in: source)
  }
}

extension SourceRange {
  func bounds(in source: String, lines: [Substring.UTF8View]) -> Range<String.Index>? {
    func index(_ location: SourceLocation) -> String.Index? {
      guard lines.indices.contains(location.line - 1), location.column > 0 else { return nil }
      let line = lines[location.line - 1]
      return line.index(line.startIndex, offsetBy: location.column - 1, limitedBy: line.endIndex)?
        .samePosition(in: source)
    }
    guard let start = index(lowerBound), let end = index(upperBound), start < end else {
      return nil
    }
    return start..<end
  }
}
