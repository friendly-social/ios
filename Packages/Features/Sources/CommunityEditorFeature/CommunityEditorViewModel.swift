import AudioPlayerFeature
import CommunityMarkdownService
import CommunityProfileService
import CommunityService
import Dependencies
import Foundation
import LinkEditorFeature
import Observation
import PhotosUI
import Sharing
import SwiftNavigation
import SwiftUI
import UIKit

@MainActor @Observable
public final class CommunityEditorViewModel {
  public typealias Format = EditorTextFormat
  public enum FormatState { case on, off, mixed }
  enum PhotoPosition { case start, afterParagraph, end }

  enum Mode { case editor, source }

  var activeBlock: CodeAttachment? {
    didSet { updateHistoryStatus() }
  }
  private var chosenMode: Mode?
  var mode: Mode {
    get { chosenMode ?? (sourceOnly ? .source : .editor) }
    set { chosenMode = newValue }
  }

  @ObservationIgnored @Dependency(EditorMediaService.self) private var mediaService
  @ObservationIgnored private var uploads: [EditorMediaFile: EditorMediaUpload] = [:]
  enum MediaPicker { case videoLibrary, files }

  private enum Destination {
    case picker(MediaPicker)
    case link(LinkEditorViewModel)
  }

  private var destination: Destination?
  var mediaPicker: MediaPicker? {
    get {
      guard case let .picker(picker) = destination else { return nil }
      return picker
    }
    set {
      if let newValue { destination = .picker(newValue) }
      else if case .picker = destination { destination = nil }
    }
  }
  var mediaPrompt: MediaPrompt?
  var mediaError: LocalizedStringResource?
  var sourceLinkRange: NSRange?
  var isTextFocused = false
  var sourceSelection: NSRange?
  @ObservationIgnored private var requestedSourceCaret: Int?
  private(set) var visibleCaret = CGRect.zero
  let suggestions = MentionSuggestionsModel()
  private var entities: [String: CommunityRichText.Entity] = [:]
  @ObservationIgnored private var sourceImportAnchor: EditorInsertionAnchor?
  private var document: EditorDocument {
    didSet {
      sourceImportAnchor?.update(from: oldValue.source, to: document.source)
      if oldValue.source != document.source { onChange?() }
    }
  }
  @ObservationIgnored public var onChange: (() -> Void)?
  let characterLimit: Int
  let allowsPhotos: Bool
  private let counterThreshold: Int
  public var markdown: String { document.source }
  @ObservationIgnored private var photoAnchor: EditorInsertionAnchor?
  public private(set) var text = NSAttributedString(string: "") {
    didSet {
      if !isEditing { photoAnchor?.update(from: oldValue.string, to: text.string) }
    }
  }
  public private(set) var selection = NSRange(location: 0, length: 0)
  public private(set) var canUndo = false
  public private(set) var canRedo = false
  public private(set) var selectedPhotoID: UUID?
  public private(set) var isImporting = false
  public private(set) var photoError: LocalizedStringResource?
  var linkAddress = "https://"
  @ObservationIgnored private let photoCollection = EditorPhotoCollection()
  @ObservationIgnored private var uploadObservation: ObserveToken?
  @ObservationIgnored private var session: CommunitySession?
  @ObservationIgnored weak var sourceTextView: UITextView?
  @ObservationIgnored private weak var textView: PhotoTextArea?
  @ObservationIgnored private var isEditing = false
  private var hasUnfinishedPhotos = false
  private var selectionVersion = 0
  private var loadedSourceOnly: Bool?
  @ObservationIgnored private let editorHistory = EditorHistory()
  @ObservationIgnored private var typingAttributes = EditorTextAttributes.make(formatBits: 0)
  var history: UndoManager {
    editorHistory.manager(for: textView, block: activeBlock)
  }

  public convenience init(source: String = "") {
    self.init(rich: .init(markdown: source, entities: [:]))
  }

  public init(source: String, characterLimit: Int, allowsPhotos: Bool) {
    document = EditorDocument(source)
    self.characterLimit = characterLimit
    self.allowsPhotos = allowsPhotos
    counterThreshold = 0
  }

  public init(rich: CommunityRichText) {
    characterLimit = Constants.characterLimit
    counterThreshold = Constants.counterThreshold
    allowsPhotos = true
    document = EditorDocument(rich.markdown)
    entities = rich.entities
  }

  package var mentionedUsers: [CommunityPost.Owner] {
    guard !entities.isEmpty else { return [] }
    var seen = Set<Int64>()
    return document.references.orderedIDs.compactMap { key in
      guard let user = entities[key]?.mentionedUser, seen.insert(user.id).inserted else {
        return nil
      }
      return user
    }
  }

  public var richText: CommunityRichText {
    guard !entities.isEmpty else { return .init(markdown: markdown) }
    let ids = document.entityIDs
    return .init(markdown: markdown, entities: entities.filter { ids.contains($0.key) })
  }

  var mentionQuery: MentionQuery? {
    guard textView?.markedTextRange == nil else { return nil }
    return MentionQuery(text: text, selection: selection)
  }

  var focusedMentionQuery: MentionQuery? { isTextFocused ? mentionQuery : nil }

  func selectMention(_ user: CommunityPost.Owner) {
    guard let query = mentionQuery else { return }
    let mention = attributedMention(user)
    edit { replace(query.range, with: mention, in: $0) }
  }

  func pastedMention(id: Int64) -> NSAttributedString? {
    suggestions.user(id: id).map(attributedMention)
  }

  func mentionUserID(for key: String, label: String) -> Int64? {
    guard case let .mention(user) = entities[key], label == "@" + user.nickname else { return nil }
    return user.id
  }

  public var plainText: String { text.editorPlainText }

  public var isMentionReply: Bool {
    guard !sourceOnly, !entities.isEmpty else { return false }
    var isSimple = true
    var hasMention = false
    EditorTextRuns.enumerate(text) { attributes, range in
      if attributes[.attachment] is EditorMention {
        hasMention = true
        return
      }
      let label = (text.string as NSString).substring(with: range)
      if attributes[.attachment] != nil || EditorTextAttributes.formatBits(in: attributes) != 0 {
        isSimple = false
      } else if let url = EditorLink.url(from: attributes[.link]),
                !MarkdownCodec.isPlainTextLink(url, label: label) {
        isSimple = false
      }
    }
    return isSimple && hasMention
  }

  var sourceMentionQuery: MentionQuery? { sourceReplacement?.query }

  func selectSourceMention(_ user: CommunityPost.Owner) {
    guard let replacement = sourceReplacement else { return }
    entities[replacement.id] = .mention(user)
    loadSource(replacement.markdown)
    sourceSelection = NSRange(location: replacement.caret, length: 0)
  }

  func highlightsMention(_ id: String) -> Bool {
    entities.highlightsMention(id, viewerID: session?.accountID)
  }

  var previewDocument: MarkdownDocument? {
    try? MarkdownDocument(source: markdown, mentions: entities.mentionNames)
  }

  public func loadRichText(_ rich: CommunityRichText) {
    if rich.entities != entities { loadedSourceOnly = nil }
    entities = rich.entities
    loadSource(rich.markdown)
  }


  public var sourceOnly: Bool {
    loadedSourceOnly ?? requiresSourceEditing
  }
  public var utf16Count: Int { markdown.utf16.count }
  var showsCharacterCount: Bool { utf16Count >= counterThreshold }
  var isOverCharacterLimit: Bool { utf16Count > characterLimit }
  var canEditInline: Bool { !sourceOnly && !text.containsEditorAttachment }
  var inlinePreview: MarkdownDocument? {
    previewDocument.map { MarkdownExcerpt(document: $0).document }
  }

  public var canPublish: Bool {
    guard !isImporting, !hasUnfinishedPhotos, document.pendingMedia.isEmpty else { return false }
    let value = markdown
    if loadedSourceOnly == false { return Self.isValidPostText(value, limit: characterLimit) }
    return Self.isValidPostText(value, limit: characterLimit) && document.pending.isEmpty
  }

  var linkEditor: LinkEditorViewModel? {
    if case let .link(editor) = destination { return editor }
    return nil
  }

  public static func isPublishable(_ source: String) -> Bool {
    let document = EditorDocument(source)
    return isValidPostText(source) && document.pending.isEmpty && document.pendingMedia.isEmpty
  }

  var canInsertPhoto: Bool { allowsPhotos && session != nil && !isImporting && !sourceOnly }
  var canSaveLink: Bool {
    EditorLink.url(from: linkAddress.trimmingCharacters(in: .whitespacesAndNewlines)) != nil
  }

  var isLinkSelected: Bool {
    _ = selectionVersion
    return selectedLink != nil
  }

  public func start(session: CommunitySession) {
    if self.session != session {
      for upload in uploads.values { upload.setNeeded(false) }
      uploads.removeAll()
    }
    self.session = session
    suggestions.start(session)
    ensureLoaded()
    restorePhotos()
    bindUploads()
  }

  public func loadSource(_ value: String) {
    cancelLinkEditing()
    if loadedSourceOnly == false, value == markdown { return }
    activeBlock?.box.field.resignFirstResponder()
    activeBlock = nil
    document = EditorDocument(value)
    text = photoCollection.decode(document, replacing: text, mentions: entities.mentionNames)
    selection = NSRange(location: loadedSourceOnly == nil ? 0 : text.length, length: 0)
    loadedSourceOnly = requiresSourceEditing
    history.removeAllActions()
    synchronizeView()
    restorePhotos()
    updateStatus()
  }

  func blockSelection(source: Bool) -> NSRange {
    ensureLoaded()
    return source
      ? sourceSelection ?? NSRange(location: markdown.utf16.count, length: 0) : selection
  }

  func insertBlock(_ block: EditorMarkdownBlock, at range: NSRange, source: Bool) {
    let input = source ? NSAttributedString(string: markdown) : text
    guard range.location >= 0, range.location <= input.length, range.length >= 0,
          range.length <= input.length - range.location else { return }
    let (insertion, terminator) = block.insertion(in: input, selection: range, source: source)
    func fragment(_ span: NSRange) -> String {
      let part = input.attributedSubstring(from: span)
      return source ? part.string : PhotoMarkdownCodec.encode(part)
    }
    let before = fragment(NSRange(location: 0, length: insertion.location))
    let end = NSMaxRange(insertion)
    let after = fragment(NSRange(location: end, length: input.length - end))
    let selected = input.attributedSubstring(from: insertion)
    let rendered = block.render(selection: selected)
    let prefix = before.isEmpty ? "" : before + terminator + "\n\n"
    let caret = prefix.utf16.count + rendered.caret
    loadSource(prefix + rendered.source + "\n\n" + after)
    requestedSourceCaret = caret
    sourceSelection = NSRange(location: caret, length: 0)
  }

  func consumeRequestedSourceCaret() -> Int? {
    defer { requestedSourceCaret = nil }
    return requestedSourceCaret
  }

  public func restoreCursor(_ position: Int?) {
    ensureLoaded()
    guard !sourceOnly else { return }
    let offset = position ?? text.length
    let valid = text.string.isEditorBoundary(offset)
    setSelection(NSRange(location: valid ? offset : text.length, length: 0))
    textView?.revealSelection()
  }

  public func prepareForSaving() async throws {
    try await photoCollection.uploads.prepareForSaving()
  }

  func attach(_ view: PhotoTextArea) {
    guard textView !== view else { return }
    ensureLoaded()
    textView = view
    photoCollection.view = view
    view.model = self
    view.photoClipboard.view = view
    view.photoClipboard.model = self
    view.pasteDelegate = view.photoClipboard
    synchronizeView()
    view.revealSelection()
    observeUploads()
    restorePhotos()
  }

  func detach(from view: PhotoTextArea) {
    guard textView === view else { return }
    detach()
  }

  func detach() {
    activeBlock?.box.field.resignFirstResponder()
    activeBlock = nil
    isTextFocused = false
    cancelLinkEditing()
    history.removeAllActions()
    textView?.resignFirstResponder()
    textView = nil
    photoCollection.view = nil
    updateStatus()
  }

  func refresh() {
    guard !isEditing else { return }
    if let view = textView {
      text = NSAttributedString(attributedString: view.textStorage)
      if selection != view.selectedRange || !valid(selection) {
        selectionChanged()
      }
    }
    if loadedSourceOnly == false {
      document = EditorDocument(PhotoMarkdownCodec.encode(text))
    }
    updateStatus()
  }

  func selectionChanged() {
    guard !isEditing, let view = textView else { return }
    // UIKit can report the new caret before the corresponding text change.
    // In that case refresh() reads both values from the same revision.
    guard view.textStorage.length == text.length else { return }
    let range = view.selectedRange
    guard valid(range) else {
      if !valid(selection) { selection = NSRange(location: text.length, length: 0) }
      selectedPhotoID = nil
      return
    }
    if view.markedTextRange == nil { normalizeTypingAttributes(in: view) }
    selectionVersion += 1
    selection = range
    selectedPhotoID = nil
    if selection.length <= 1, selection.location < text.length {
      selectedPhotoID = (text.attribute(.attachment, at: selection.location, effectiveRange: nil) as? PhotoAttachment)?.id
    }
    if view.markedTextRange == nil, selection.length == 0, let link = selectedLink,
      selection.location == NSMaxRange(link.range)
    {
      view.typingAttributes.removeValue(forKey: .link)
    }
    updateHistoryStatus()
  }

  func setSelection(_ value: NSRange) {
    ensureLoaded()
    guard valid(value) else { return }
    selection = value
    textView?.selectedRange = value
  }

  func updateVisibleCaret(in view: UITextView) {
    guard view.isFirstResponder, let range = view.selectedTextRange else { return }
    let rect = view.caretRect(for: range.end).offsetBy(dx: 0, dy: -view.bounds.minY)
    if visibleCaret != rect { visibleCaret = rect }
  }

  package func resignFocus() {
    activeBlock?.box.field.resignFirstResponder()
    textView?.resignFirstResponder()
    sourceTextView?.resignFirstResponder()
  }

  func prepareForModeChange() {
    resignFocus()
    history.removeAllActions()
    loadSource(markdown)
  }

  func updateFonts() {
    guard let view = textView else { return }
    isEditing = true
    editorHistory.synchronize(in: history) { updateTextFonts(in: view) }
    isEditing = false
  }

  func undo() { history.undo(); refresh() }

  func redo() { history.redo(); refresh() }

  var formatting: EditorFormatting {
    _ = selectionVersion
    ensureLoaded()
    guard valid(selection) else { return EditorFormatting(common: 0, present: 0) }
    return EditorSelection(text: text, range: selection)
      .formatting(typing: textView?.typingAttributes ?? typingAttributes)
  }

  func state(for format: Format) -> FormatState { formatting.state(for: format) }

  func toggle(_ format: Format) {
    ensureLoaded()
    if format == .quote {
      setQuote(enabled: state(for: .quote) != .on)
      return
    }
    if selection.length == 0 {
      var attributes = textView?.typingAttributes ?? typingAttributes
      let bits = EditorTextAttributes.formatBits(in: attributes) ^ format.rawValue
      attributes.merge(EditorTextAttributes.make(formatBits: bits)) { _, new in new }
      typingAttributes = attributes
      textView?.typingAttributes = attributes
      selectionVersion += 1
      return
    }
    let enable = state(for: format) != .on
    edit { result in
      EditorTextAttributes.update(result, range: selection) { bits in
        enable ? bits | format.rawValue : bits & ~format.rawValue
      }
    }
  }

  func editLink() {
    ensureLoaded()
    if let link = selectedLink { beginLinkEditing(in: link.range, url: link.url) }
    else {
      presentLink(
        .init(
          range: selection,
          originalURL: nil,
          title: (text.string as NSString).substring(with: selection)
        )
      )
    }
  }

  func beginLinkEditing(in range: NSRange, url: URL) {
    guard valid(range) else { return }
    setSelection(range)
    presentLink(
      .init(
        range: range,
        originalURL: url,
        title: (text.string as NSString).substring(with: range)
      )
    )
  }

  func cancelLinkEditing() {
    if case .link = destination { destination = nil }
  }

  func importPhotos(_ items: [PhotosPickerItem]) async {
    guard allowsPhotos, let session, !isImporting else { return }
    ensureLoaded()
    photoAnchor = EditorInsertionAnchor(selection)
    isImporting = true
    photoError = nil
    defer {
      photoAnchor = nil
      isImporting = false
    }
    for item in items {
      do {
        try Task.checkCancellation()
        let photo = try await photoCollection.prepare(item, session: session)
        guard self.session == session else { return }
        insertPhoto(photo)
      } catch is CancellationError { return }
      catch {
        guard !Task.isCancelled else { return }
        photoError = .editorPhotoImportError
      }
    }
  }

  func insertPhoto(_ photo: PhotoAttachment) {
    ensureLoaded()
    let target = photoAnchor?.range ?? selection
    guard valid(target) else { return }
    let current = selection
    let previousLength = text.length
    var next: EditorInsertionAnchor?
    edit { result in
      replaceBlockRange(target, with: photo, in: result)
      if photoAnchor != nil {
        next = EditorInsertionAnchor(selection)
        if current != target {
          selection = EditorDocument.adjust(
            current, replacing: target, length: result.length - previousLength + target.length)
        }
      }
    }
    photoAnchor = next
    registerPastedPhoto(photo)
    textView?.becomeFirstResponder()
  }

  func registerPastedPhoto(_ photo: PhotoAttachment) {
    if photo.ready { photoCollection.uploads.remember(photo.sourceID, url: photo.sourceURL) }
    photoCollection.add(photo, session: session, retry: { [weak self] in self?.retryPhotos() })
    observeUploads()
    applyUploadStates(photoCollection.uploads.states.wrappedValue)
  }

  func dismissPhotoError() { photoError = nil }

  func retryPhotos() {
    photoError = nil
    guard let session else { return }
    photoCollection.retry(
      photos: photos(),
      pending: sourceOnly ? document.pending.compactMap(\.id) : [],
      session: session
    )
  }

  func photoIDs() -> [UUID] { photos().map(\.id) }

  func movePhoto(to destination: PhotoPosition) {
    guard let id = selectedPhotoID, let range = photoParagraph(id) else { return }
    let content = text.attributedSubstring(from: range)
    edit { result in
      result.deleteCharacters(in: range)
      let position: Int
      switch destination {
      case .start: position = 0
      case .afterParagraph:
        let caret = min(range.location, result.length)
        position = (result.string as NSString).paragraphRange(for: NSRange(location: caret, length: 0)).upperBound
      case .end: position = result.length
      }
      let moved = NSMutableAttributedString(attributedString: content)
      if position > 0, (result.string as NSString).character(at: position - 1) != Constants.lineFeed {
        moved.insert(NSAttributedString(string: "\n", attributes: EditorTextAttributes.make(formatBits: 0)), at: 0)
      }
      if !moved.string.hasSuffix("\n") { moved.append(NSAttributedString(string: "\n")) }
      result.insert(moved, at: position)
      selection = NSRange(location: position + moved.length, length: 0)
    }
    textView?.scrollRangeToVisible(selection)
  }

  func removePhoto() {
    guard let id = selectedPhotoID, let range = photoParagraph(id) else { return }
    edit { result in
      result.deleteCharacters(in: range)
      selection = NSRange(location: min(range.location, result.length), length: 0)
      selectedPhotoID = nil
    }
  }
}

extension CommunityEditorViewModel {
  func insertMentionTrigger() {
    ensureLoaded()
    let source = mode == .source
    let selected = blockSelection(source: source)
    let range = NSRange(location: NSMaxRange(selected), length: 0)
    let input = source ? markdown : text.string
    guard input.isEditorBoundary(range.location), let r = Range(range, in: input) else { return }
    let previous = input[..<r.lowerBound].last
    if previous == "@" {
      if source {
        sourceSelection = range
        requestedSourceCaret = range.location
      } else {
        setSelection(range)
        textView?.becomeFirstResponder()
      }
      return
    }
    let value = (previous?.isWhitespace ?? true) ? "@" : " @"
    if source {
      replaceSource(range, with: value, caret: range.location + value.utf16.count)
    } else {
      let mention = NSAttributedString(
        string: value, attributes: EditorTextAttributes.make(formatBits: 0))
      edit { replace(range, with: mention, in: $0) }
      textView?.becomeFirstResponder()
    }
  }

  func applySourceCommand(_ command: EditorSourceCommand, range: NSRange? = nil) {
    let selection = range ?? blockSelection(source: true)
    guard let change = command.change(in: markdown, selection: selection) else { return }
    replaceSource(change.range, with: change.replacement, caret: change.caret)
  }

  func clearFormatting() {
    ensureLoaded()
    if selection.length == 0 {
      typingAttributes = EditorTextAttributes.make(formatBits: 0)
      textView?.typingAttributes = typingAttributes
      selectionVersion += 1
      return
    }
    let paragraphs = (text.string as NSString).paragraphRange(for: selection)
    edit {
      EditorTextAttributes.update($0, range: selection) { _ in 0 }
      $0.removeAttribute(.paragraphStyle, range: paragraphs)
    }
  }

  func blockRange(_ block: EditorBlockAttachment) -> NSRange? {
    EditorBlocks.range(of: block, in: text)
  }

  var editorAudio: MediaPlaybackModel? { textView?.audio }

  func importMedia(_ input: EditorMediaInput) async {
    guard allowsPhotos, let session, !isImporting else { return }
    let sourceMode = mode == .source
    let range = blockSelection(source: sourceMode)
    if sourceMode { sourceImportAnchor = EditorInsertionAnchor(range) }
    else { photoAnchor = EditorInsertionAnchor(range) }
    isImporting = true
    defer {
      photoAnchor = nil
      sourceImportAnchor = nil
      isImporting = false
    }
    do {
      let file = try await mediaService.stage(input: input, session: session)
      try Task.checkCancellation()
      guard self.session == session else { return }
      if mode == .source || sourceOnly {
        let target = sourceImportAnchor?.range ?? blockSelection(source: true)
        insertBlock(.media(file.placeholder), at: target, source: true)
      } else if let block = MediaAttachment(markdown: file.placeholder) {
        insertEditableMedia(block, at: photoAnchor?.range ?? selection)
      }
    } catch is CancellationError {
      return
    } catch EditorMediaError.tooLarge {
      mediaError = .editorMediaTooLarge
    } catch {
      mediaError = .editorMediaInvalid
    }
  }

  func insertEditableMedia(_ block: MediaAttachment, at range: NSRange) {
    guard valid(range), text.string.isEditorBoundary(NSMaxRange(range)) else { return }
    let caret = NSRange(location: NSMaxRange(range), length: 0)
    edit { replaceBlockRange(caret, with: block, in: $0) }
    textView?.becomeFirstResponder()
    textView?.revealSelection()
  }

  func insertEditableCode() {
    ensureLoaded()
    guard valid(selection), text.string.isEditorBoundary(selection.location),
      text.string.isEditorBoundary(NSMaxRange(selection))
    else { return }
    let selected = text.attributedSubstring(from: selection)
    let attachment = selected.containsEditorAttachment
    let range = attachment ? NSRange(location: NSMaxRange(selection), length: 0) : selection
    let block = CodeAttachment(code: attachment ? "" : selected.string)
    block.model = self
    block.focusOnLoad = textView != nil
    edit { replaceBlockRange(range, with: block, in: $0) }
    textView?.scrollRangeToVisible(selection)
    Task { @MainActor [weak self, weak block] in
      guard let self, let block, block.focusOnLoad, blockRange(block) != nil else { return }
      textView?.layoutIfNeeded()
      block.box.focus()
    }
  }

  func removeBlock(_ block: CodeAttachment, keepText: Bool) {
    guard let range = blockRange(block) else { return }
    block.box.field.resignFirstResponder()
    edit {
      replace(
        range,
        with: NSAttributedString(
          string: keepText ? block.code : "", attributes: EditorTextAttributes.make(formatBits: 0)),
        in: $0)
    }
    textView?.becomeFirstResponder()
  }

  func recordCode(_ block: CodeAttachment, previous: String, language: String? = nil) {
    guard blockRange(block) != nil else { return }
    let previousLanguage = language ?? block.language
    editorHistory.perform(in: history) {
      history.registerUndo(withTarget: self) { model in
        guard model.blockRange(block) != nil else { return }
        model.recordCode(block, previous: block.code, language: block.language)
        block.language = previousLanguage
        block.box.configureMenus()
        block.code = previous
        block.box.field.text = previous
        block.box.highlight()
        model.codeChanged(block)
      }
    }
    updateHistoryStatus()
  }

  func changeLanguage(_ block: CodeAttachment, to language: String) {
    guard blockRange(block) != nil, block.language != language else { return }
    let old = block.language
    editorHistory.perform(in: history) {
      history.registerUndo(withTarget: self) { $0.changeLanguage(block, to: old) }
    }
    block.language = language
    block.box.configureMenus()
    block.box.highlight()
    refresh()
  }

  func codeChanged(_ block: CodeAttachment) {
    refresh()
    resizeBlock(block)
    Task { @MainActor [weak self] in self?.updateHistoryStatus() }
  }

  func resizeBlock(_ block: EditorBlockAttachment) {
    guard let view = textView, let layout = view.textLayoutManager else { return }
    let box = block.blockView
    let next = block.height(for: box.bounds.width)
    if abs(box.bounds.height - next) > 0.5 {
      box.bounds.size.height = next
      layout.invalidateLayout(for: layout.documentRange)
      view.setNeedsLayout()
    }
  }

  func registerBlockView(_ view: UIView) {
    textView?.registerBlockView(view)
  }

  func revealCode(_ input: UITextView, rect: CGRect) {
    guard let view = textView else { return }
    view.scrollRectToVisible(input.convert(rect, to: view).insetBy(dx: 0, dy: -16), animated: false)
  }
  func moveBlock(_ block: EditorBlockAttachment, to target: Int) {
    guard let move = EditorBlocks.move(block, in: text, to: target) else { return }
    activeBlock?.box.field.resignFirstResponder()
    edit { result in
      result.deleteCharacters(in: move.origin)
      replaceBlockRange(NSRange(location: move.offset, length: 0), with: block, in: result)
    }
    textView?.layoutIfNeeded()
  }
}

extension CommunityEditorViewModel {
  func bindMedia(_ block: MediaAttachment) {
    guard let file = EditorMediaFile(block.media) else { return }
    block.upload = upload(for: file)
  }

  var pendingMedia: [EditorMediaUpload] {
    var seen = Set<EditorMediaFile>()
    return document.pendingMedia.compactMap { item in
      seen.insert(item.file).inserted ? uploads[item.file] : nil
    }
  }
}

private extension CommunityEditorViewModel {
  private func upload(for file: EditorMediaFile) -> EditorMediaUpload? {
    guard let session else { return nil }
    if let upload = uploads[file] {
      if upload.published != nil {
        Task { @MainActor [weak self] in self?.resolveMedia(file) }
      }
      return upload
    }
    let upload = withDependencies(from: self) {
      EditorMediaUpload(file: file, session: session) { [weak self] in
        self?.resolveMedia(file)
      }
    }
    uploads[file] = upload
    upload.start()
    return upload
  }

  private func updateTextFonts(in view: PhotoTextArea) {
    EditorTextRuns.enumerate(text) { attributes, range in
      guard attributes[.attachment] == nil else { return }
      let bits = EditorTextAttributes.formatBits(in: attributes)
      if let font = EditorTextAttributes.make(formatBits: bits)[.font] {
        view.textStorage.addAttribute(.font, value: font, range: range)
      }
    }
    let bits = EditorTextAttributes.formatBits(in: view.typingAttributes)
    view.typingAttributes[.font] = EditorTextAttributes.make(formatBits: bits)[.font]
    text = NSAttributedString(attributedString: view.textStorage)
  }

  private func setQuote(enabled: Bool) {
    let range = (text.string as NSString).paragraphRange(for: selection)
    var attributes = textView?.typingAttributes ?? typingAttributes
    attributes[.paragraphStyle] = enabled ? EditorQuote.style : nil
    if range.length > 0 {
      edit { result in
        EditorQuote.apply(to: result, range: range, enabled: enabled)
        typingAttributes = attributes
      }
    } else {
      typingAttributes = attributes
      textView?.typingAttributes = attributes
    }
    selectionVersion += 1
    textView?.setNeedsLayout()
  }

  private func replaceBlockRange(
    _ range: NSRange, with block: NSTextAttachment, in result: NSMutableAttributedString
  ) {
    let insertion = EditorBlocks.insertion(
      NSAttributedString(attachment: block), replacing: range, in: result)
    replace(range, with: insertion, in: result)
    if !insertion.string.hasSuffix("\n") { selection.location += 1 }
  }

  private func replaceSource(_ range: NSRange, with replacement: String, caret: Int) {
    let next = (markdown as NSString).replacingCharacters(in: range, with: replacement)
    loadSource(next)
    sourceSelection = NSRange(location: caret, length: 0)
    requestedSourceCaret = caret
  }

  private struct SourceReplacement {
    let query: MentionQuery
    let id: String
    let markdown: String
    let caret: Int
  }

  private var sourceReplacement: SourceReplacement? {
    guard let sourceSelection else { return nil }
    let text = NSAttributedString(string: markdown)
    guard let query = MentionQuery(text: text, selection: sourceSelection),
      let range = Range(query.range, in: markdown)
    else { return nil }
    let id = nextMentionID()
    let marker = CommunityEntityReference.markdown(id: id)
    let source = markdown.replacingCharacters(in: range, with: marker)
    guard CommunityEntityReferences(source: source).ids.contains(id) else { return nil }
    let caret = query.range.location + marker.utf16.count
    return .init(query: query, id: id, markdown: source, caret: caret)
  }

  private func attributedMention(_ user: CommunityPost.Owner) -> NSAttributedString {
    let id = nextMentionID()
    entities[id] = .mention(user)
    return EditorMention(id: id, name: user.nickname).text
  }

  private func nextMentionID() -> String {
    let reserved = document.entityIDs
    var id = 0
    while entities[String(id)] != nil || reserved.contains(String(id)) { id += 1 }
    return String(id)
  }

  private struct LinkEdit {
    let range: NSRange
    let originalURL: URL?
    let title: String
  }

  private func presentLink(_ draft: LinkEdit) {
    let editor = LinkEditorViewModel(
      address: draft.originalURL?.absoluteString ?? "",
      kind: .hyperlink,
      context: draft.title.isEmpty ? nil : draft.title
    ) { [weak self] url in self?.updateLink(draft, url: url) }
    destination = .link(editor)
  }

  private func normalizeTypingAttributes(in view: PhotoTextArea) {
    var attributes = view.typingAttributes
    let bits = EditorTextAttributes.formatBits(in: attributes)
    attributes.removeValue(forKey: .attachment)
    attributes.merge(EditorTextAttributes.make(formatBits: bits)) { _, normalized in normalized }
    typingAttributes = attributes
    view.typingAttributes = attributes
  }

  private var requiresSourceEditing: Bool {
    PhotoMarkdownCodec.requiresSourceEditing(document, mentions: entities.mentionNames)
  }

  private func ensureLoaded() { if loadedSourceOnly == nil { loadSource(markdown) } }

  private func bindUploads() {
    if sourceOnly || mode == .source {
      for item in document.pendingMedia { _ = upload(for: item.file) }
    }
    EditorTextRuns.enumerate(text) { attrs, _ in
      (attrs[.attachment] as? EditorBlockAttachment)?.model = self
      if let block = attrs[.attachment] as? MediaAttachment { bindMedia(block) }
    }
  }

  private func resolveMedia(_ file: EditorMediaFile) {
    guard let upload = uploads[file], case let .ready(media, markup) = upload.phase else { return }
    let addresses = document.pendingMedia.filter { $0.file == file }
    guard !addresses.isEmpty else { return }
    if mode != .source && !sourceOnly {
      refresh()
      return
    }
    let source = NSMutableString(string: markdown)
    let input = sourceTextView?.text == markdown ? sourceTextView : nil
    let address = media.url.absoluteString.replacingOccurrences(of: "&", with: "&amp;")
    for item in addresses.reversed() {
      let start = item.range.location - "<\(file.kind.rawValue) src=\"".utf16.count
      let whole = NSRange(location: start, length: file.placeholder.utf16.count)
      let canonical = start >= 0 && NSMaxRange(whole) <= source.length
        && source.substring(with: whole) == file.placeholder
      let range = canonical ? whole : item.range
      let replacement = canonical ? markup : address
      adjustPrompt(replacing: range, length: replacement.utf16.count)
      if let current = sourceSelection {
        sourceSelection = EditorDocument.adjust(
          current, replacing: range, length: replacement.utf16.count)
      }
      source.replaceCharacters(in: range, with: replacement)
      input?.textStorage.replaceCharacters(in: range, with: replacement)
    }
    if let input, let sourceSelection { input.selectedRange = sourceSelection }
    loadSource(source as String)
  }

  private func synchronizeView() {
    bindUploads()
    guard let view = textView else { return }
    isEditing = true
    view.attributedText = text
    view.selectedRange = selection
    view.typingAttributes = typingAttributes
    isEditing = false
  }

  private func replace(
    _ range: NSRange,
    with value: NSAttributedString,
    in result: NSMutableAttributedString
  ) {
    result.replaceCharacters(in: range, with: value)
    selection = NSRange(location: range.location + value.length, length: 0)
    typingAttributes = EditorTextAttributes.make(formatBits: 0)
  }

  private func edit(_ operation: (NSMutableAttributedString) -> Void) {
    editorHistory.perform(in: history) {
      registerSnapshot()
      editorHistory.synchronize(in: history) {
        let result = NSMutableAttributedString(attributedString: text)
        operation(result)
        text = NSAttributedString(attributedString: result)
        synchronizeView()
      }
    }
    refresh()
  }

  private func registerSnapshot() {
    let snapshot = text
    let previousSelection = selection
    let attributes = textView?.typingAttributes ?? typingAttributes
    history.registerUndo(withTarget: self) { model in
      model.registerSnapshot()
      model.editorHistory.synchronize(in: model.history) {
        model.text = snapshot
        model.selection = previousSelection
        model.typingAttributes = attributes
        model.synchronizeView()
      }
      model.refresh()
    }
  }

  private var selectedLink: (range: NSRange, url: URL)? {
    EditorSelection(text: text, range: selection).link
  }

  private func valid(_ range: NSRange) -> Bool {
    range.location >= 0 && range.location <= text.length && range.length >= 0
      && range.length <= text.length - range.location
  }

  private func updateLink(_ draft: LinkEdit, url: URL?) {
    defer { cancelLinkEditing() }
    guard valid(draft.range), (text.string as NSString).substring(with: draft.range) == draft.title else { return }
    var current = true
    text.enumerateAttribute(.link, in: draft.range) { value, _, _ in
      current = current && EditorLink.url(from: value) == draft.originalURL
    }
    guard current, url != draft.originalURL else { return }
    edit { result in
      if draft.range.length == 0, let url {
        let label = NSAttributedString(string: url.absoluteString,
          attributes: EditorTextAttributes.make(formatBits: 0).merging([.link: url]) { _, new in new })
        result.insert(label, at: draft.range.location)
        selection = NSRange(location: draft.range.location + label.length, length: 0)
      } else {
        if let url { result.addAttribute(.link, value: url, range: draft.range) }
        else { result.removeAttribute(.link, range: draft.range) }
        selection = NSRange(location: NSMaxRange(draft.range), length: 0)
      }
      typingAttributes.removeValue(forKey: .link)
    }
    textView?.typingAttributes.removeValue(forKey: .link)
  }

  private func photoParagraph(_ id: UUID) -> NSRange? {
    var found: NSRange?
    EditorTextRuns.enumerate(text) { attributes, range in
      guard (attributes[.attachment] as? PhotoAttachment)?.id == id else { return }
      let paragraph = (text.string as NSString).paragraphRange(for: range)
      let content = (text.string as NSString).substring(with: paragraph)
      found = content == "\u{fffc}\n" || content == "\u{fffc}" ? paragraph : range
    }
    return found
  }

  private func restorePhotos() {
    photoCollection.restore(
      photos: photos(),
      pending: sourceOnly ? document.pending.compactMap(\.id) : [],
      session: session,
      retry: { [weak self] in self?.retryPhotos() }
    )
    observeUploads()
    applyUploadStates(photoCollection.uploads.states.wrappedValue)
  }

  private func photos() -> [PhotoAttachment] {
    photoCollection.photos(in: text)
  }

  private func observeUploads() {
    guard uploadObservation == nil else { return }
    let states = photoCollection.uploads.states
    uploadObservation = observe { @MainActor [weak self] in
      guard let self else { return }
      applyUploadStates(states.wrappedValue)
    }
  }

  private func applyUploadStates(_ states: [UUID: EditorPhotoUploads.State]) {
    let changed = photoCollection.apply(states)
    if (sourceOnly || changed), let updated = document.resolvingPhotos(
      states,
      selection: &sourceSelection,
      adjustPrompt: adjustPrompt
    ) {
      // Only replace the image destination. Re-encoding the whole draft normalizes code fences.
      if sourceOnly {
        loadSource(updated)
        return
      }
      document = EditorDocument(updated)
      updateStatus()
    } else if changed {
      refresh()
    } else {
      updateStatus()
    }
  }

  private func adjustPrompt(replacing range: NSRange, length: Int) {
    guard mode == .source else { return }
    if let current = sourceLinkRange {
      sourceLinkRange = EditorDocument.adjust(current, replacing: range, length: length)
    }
    if let prompt = mediaPrompt {
      prompt.range = EditorDocument.adjust(prompt.range, replacing: range, length: length)
    }
  }

  private func updateStatus() {
    if !uploads.isEmpty {
      let needed = Set(document.pendingMedia.map(\.file))
      for (file, upload) in uploads { upload.setNeeded(needed.contains(file)) }
    }
    updateHistoryStatus()
    hasUnfinishedPhotos = photos().contains { !$0.ready }
  }

  private func updateHistoryStatus() {
    canUndo = history.canUndo
    canRedo = history.canRedo
  }

  private static func isValidPostText(
    _ source: String,
    limit: Int = Constants.characterLimit
  ) -> Bool {
    !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && source.utf16.count <= limit
  }
}

private enum Constants {
  static let characterLimit = 10_240
  static let counterThreshold = 10_000
  static let lineFeed: unichar = 10
}
