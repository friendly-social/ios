import CommunityMarkdownService
import Foundation
import Observation

extension CommunityEditorViewModel {
  @MainActor @Observable
  final class MediaPrompt {
    let attachment: MarkdownMedia.Attachment
    var range: NSRange
    var address = ""

    init(attachment: MarkdownMedia.Attachment, range: NSRange) {
      self.attachment = attachment
      self.range = range
    }

    var markup: String? { attachment.markdown(for: address) }
  }

  func promptForSourceLink() {
    sourceLinkRange = blockSelection(source: true)
    linkAddress = "https://"
  }

  func insertSourceLink() {
    guard let range = sourceLinkRange,
      let url = EditorLink.url(from: linkAddress.trimmingCharacters(in: .whitespacesAndNewlines))
    else { return }
    applySourceCommand(.link(url), range: range)
    sourceLinkRange = nil
  }

  func prompt(for attachment: MarkdownMedia.Attachment) {
    let range = blockSelection(source: mode == .source)
    resignFocus()
    mediaPrompt = MediaPrompt(attachment: attachment, range: range)
  }

  func insertMedia(_ prompt: MediaPrompt) {
    guard let markup = prompt.markup else { return }
    if mode == .source {
      insertBlock(.media(markup), at: prompt.range, source: true)
    } else if let block = MediaAttachment(markdown: markup) {
      insertEditableMedia(block, at: prompt.range)
    }
  }

  func insertCodeBlock() {
    if mode == .editor {
      insertEditableCode()
    } else {
      insertBlock(.code, at: blockSelection(source: true), source: true)
    }
  }
}
