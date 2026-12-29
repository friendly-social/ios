import Foundation
import UIKit
import UniformTypeIdentifiers

@MainActor final class PhotoClipboard: NSObject, UITextPasteDelegate {
  var compact = false
  weak var view: PhotoTextArea?
  weak var model: CommunityEditorViewModel?

  func captureSelection() -> NSAttributedString? {
    guard let view else { return nil }
    let range = view.selectedRange
    guard range.length > 0, range.location <= view.textStorage.length,
      range.length <= view.textStorage.length - range.location else { return nil }
    return view.textStorage.attributedSubstring(from: range)
  }

  func remember(_ text: NSAttributedString?) {
    guard let text else { return }
    let fragment = PhotoFragment(text) { self.model?.mentionUserID(for: $0, label: $1) }
    guard let data = fragment.encodedData(maximumBytes: PhotoFragment.maximumEncodedBytes) else {
      return
    }
    var item: [String: Any] = [
      UTType.utf8PlainText.identifier: text.editorPlainText,
      PhotoFragment.typeIdentifier: data,
    ]
    if let formatted = formattedText(text) { item[formatted.type.identifier] = formatted.data }
    UIPasteboard.general.setItems([item])
  }

  func textPasteConfigurationSupporting(
    _ supporting: any UITextPasteConfigurationSupporting, transform item: any UITextPasteItem
  ) {
    guard item.itemProvider.hasItemConformingToTypeIdentifier(PhotoFragment.typeIdentifier) else {
      item.setDefaultResult()
      return
    }
    let complete: @MainActor @Sendable (Data?) async -> Void = { data in
      guard let data, data.count <= PhotoFragment.maximumEncodedBytes,
            let fragment = try? JSONDecoder().decode(PhotoFragment.self, from: data) else {
        item.setDefaultResult()
        return
      }
      if fragment.containsMentions { await self.model?.suggestions.load() }
      let text = fragment.attributedText { self.model?.pastedMention(id: $0) }
      guard let text else {
        item.setDefaultResult()
        return
      }
      item.setResult(attributedString: text)
    }
    item.itemProvider.loadDataRepresentation(forTypeIdentifier: PhotoFragment.typeIdentifier) {
      data, _ in
      Task { @MainActor in await complete(data) }
    }
  }

  func textPasteConfigurationSupporting(
    _ supporting: any UITextPasteConfigurationSupporting,
    combineItemAttributedStrings strings: [NSAttributedString], for range: UITextRange
  ) -> NSAttributedString {
    let result = NSMutableAttributedString(string: "")
    strings.forEach { result.append($0) }
    if model?.allowsPhotos == false { return textWithoutAttachments(result) }
    if compact { return compactText(result) }
    normalizeAttachments(in: result)
    guard let view else { return result }
    let start = view.offset(from: view.beginningOfDocument, to: range.start)
    let end = view.offset(from: view.beginningOfDocument, to: range.end)
    guard start >= 0, end >= start, end <= view.textStorage.length else { return result }
    return EditorBlocks.insertion(
      result, replacing: NSRange(location: start, length: end - start), in: view.textStorage)
  }
}

private extension PhotoClipboard {
  private func textWithoutAttachments(_ input: NSAttributedString) -> NSAttributedString {
    let result = NSMutableAttributedString(string: "")
    let source = input.string as NSString
    EditorTextRuns.enumerate(input) { attributes, range in
      guard attributes[.attachment] == nil else { return }
      let text = source.substring(with: range)
      result.append(NSAttributedString(string: text, attributes: attributes))
    }
    return result
  }

  private func formattedText(_ text: NSAttributedString) -> (type: UTType, data: Data)? {
    let export = NSMutableAttributedString(string: "")
    EditorTextRuns.enumerate(text) { attributes, range in
      if let mention = attributes[.attachment] as? EditorMention {
        export.append(NSAttributedString(string: mention.label))
      } else if let block = attributes[.attachment] as? CodeAttachment {
        let font = UIFont.preferredFont(forTextStyle: .body)
        export.append(NSAttributedString(
          string: block.code,
          attributes: [.font: UIFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular)]
        ))
      } else if let media = attributes[.attachment] as? MediaAttachment {
        export.append(NSAttributedString(string: media.markdown))
      } else {
        export.append(text.attributedSubstring(from: range))
      }
    }
    let range = NSRange(location: 0, length: export.length)
    export.removeAttribute(.foregroundColor, range: range)
    export.removeAttribute(.backgroundColor, range: range)
    let hasImage = export.containsEditorAttachment
    let format: NSAttributedString.DocumentType = hasImage ? .rtfd : .rtf
    let type: UTType = hasImage ? .flatRTFD : .rtf
    guard let data = try? export.data(from: range, documentAttributes: [.documentType: format])
    else { return nil }
    return (type, data)
  }

  private func compactText(_ input: NSAttributedString) -> NSAttributedString {
    let result = NSMutableAttributedString(string: "")
    EditorTextRuns.enumerate(input) { attributes, range in
      if let mention = attributes[.attachment] as? EditorMention {
        result.append(mention.text)
      } else if attributes[.attachment] == nil {
        result.append(NSAttributedString(
          string: (input.string as NSString).substring(with: range),
          attributes: EditorTextAttributes.make(formatBits: 0)
        ))
      }
    }
    return result
  }

  private func normalizeAttachments(in result: NSMutableAttributedString) {
    var usedIDs = Set(model?.photoIDs() ?? [])
    var imported: [ObjectIdentifier: PhotoAttachment] = [:]
    let snapshot = NSAttributedString(attributedString: result)
    EditorTextRuns.enumerate(snapshot) { attributes, range in
      guard let attachment = attributes[.attachment] as? NSTextAttachment else {
        result.removeAttribute(.attachment, range: range)
        return
      }
      if let media = attachment as? MediaAttachment {
        guard let copy = MediaAttachment(markdown: media.markdown) else { return }
        copy.model = model
        model?.bindMedia(copy)
        result.addAttribute(.attachment, value: copy, range: range)
        return
      }
      if let code = attachment as? CodeAttachment {
        let copy = CodeAttachment(code: code.code, language: code.language)
        copy.model = model
        result.addAttribute(.attachment, value: copy, range: range)
        return
      }
      if attachment is EditorMention { return }
      guard let original = resolvedPhoto(attachment, imported: &imported) else { return }
      let photo = normalized(original, usedIDs: usedIDs)
      usedIDs.insert(photo.id)
      result.addAttribute(.attachment, value: photo, range: range)
      model?.registerPastedPhoto(photo)
    }
  }

  private func normalized(_ original: PhotoAttachment, usedIDs: Set<UUID>) -> PhotoAttachment {
    guard usedIDs.contains(original.id) else { return original }
    let copy = PhotoAttachment(id: UUID(), sourceID: original.sourceID,
      sourceURL: original.sourceURL, preview: original.image)
    copy.ready = original.ready
    copy.hasLoadedPreview = original.hasLoadedPreview
    copy.alt = original.alt
    return copy
  }

  private func resolvedPhoto(
    _ attachment: NSTextAttachment, imported: inout [ObjectIdentifier: PhotoAttachment]
  ) -> PhotoAttachment? {
    if let photo = attachment as? PhotoAttachment { return photo }
    let identity = ObjectIdentifier(attachment)
    if let photo = imported[identity] { return photo }
    let data = attachment.contents ?? attachment.fileWrapper?.regularFileContents
    let image = data.flatMap { PhotoImagePreview.decode($0) }
      ?? attachment.image.flatMap(PhotoImagePreview.bounded)
    guard let image else { return nil }
    let photo = PhotoAttachment(id: UUID(), preview: image)
    imported[identity] = photo
    return photo
  }
}
