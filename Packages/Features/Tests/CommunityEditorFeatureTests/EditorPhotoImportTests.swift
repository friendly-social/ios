@testable import CommunityEditorFeature
import CommunityProfileService
import Dependencies
import Foundation
import PhotosUI
import SwiftUI
import Synchronization
import Testing

@MainActor struct EditorPhotoImportTests {
  private let session = CommunitySession(accountID: 7, token: "token", sessionID: "session")

  @Test func delayedPhotoDoesNotReplaceANewerSelection() async throws {
    let picker = ImportSelection()
    let remote = try #require(URL(string: "https://example.org/test.jpg"))
    var service = EditorPhotoService.testValue
    service.selectionData = { _ in await picker.data() }
    service.restore = { _, _, _ in .init(preview: Data(), uploadedURL: remote) }
    let model = model(service: service)
    model.loadSource("one two")
    model.setSelection(NSRange(location: 3, length: 0))
    let task = Task { await model.importPhotos([.init(itemIdentifier: "delayed")]) }
    await picker.started()
    model.setSelection(NSRange(location: 4, length: 3))
    await picker.finish()
    await task.value
    #expect(model.text.string == "one\n\u{fffc}\n two")
    #expect(model.text.attributedSubstring(from: model.selection).string == "two")
  }

  @Test func pendingAnchorFollowsUnicodeEditsBeforeTheSelection() {
    var anchor = EditorInsertionAnchor(NSRange(location: 3, length: 3))
    anchor.update(from: "ab xyz", to: "👋ab xyz")
    #expect(anchor.range == NSRange(location: 5, length: 3))
    anchor.update(from: "👋ab xyz", to: "👋ab hello")
    #expect(anchor.range == NSRange(location: 5, length: 0))
  }

  @Test func cancelledImportStopsBeforeNextItemWithoutShowingAnError() async {
    let calls = Mutex(0)
    var service = EditorPhotoService.testValue
    service.selectionData = { _ in
      calls.withLock { $0 += 1 }
      throw CancellationError()
    }
    let model = model(service: service)
    await model.importPhotos([.init(itemIdentifier: "first"), .init(itemIdentifier: "second")])
    #expect(calls.withLock { $0 } == 1)
    #expect(model.photoError == nil)
    #expect(!model.isImporting)
    #expect(model.photoIDs().isEmpty)
  }

  @Test func cancelledTaskDoesNotPrepareAnImageReturnedByThePicker() async {
    let selection = ImportSelection()
    let preparations = Mutex(0)
    var service = EditorPhotoService.testValue
    service.selectionData = { _ in await selection.data() }
    service.restore = { _, _, _ in
      preparations.withLock { $0 += 1 }
      return .init(preview: Data())
    }
    let model = model(service: service)
    let task = Task { await model.importPhotos([.init(itemIdentifier: "fixture")]) }
    await selection.started()
    task.cancel()
    await selection.finish()
    await task.value
    #expect(preparations.withLock { $0 } == 0)
    #expect(model.photoError == nil)
    #expect(!model.isImporting)
    #expect(model.photoIDs().isEmpty)
  }
}

private extension EditorPhotoImportTests {
  private func model(service: EditorPhotoService) -> CommunityEditorViewModel {
    let model = withDependencies { $0[EditorPhotoService.self] = service } operation: {
      CommunityEditorViewModel()
    }
    model.start(session: session)
    return model
  }
}

private actor ImportSelection {
  private var completion: CheckedContinuation<Data, Never>?
  private var start: CheckedContinuation<Void, Never>?

  func data() async -> Data {
    await withCheckedContinuation {
      completion = $0
      start?.resume()
      start = nil
    }
  }

  func started() async {
    guard completion == nil else { return }
    await withCheckedContinuation { start = $0 }
  }

  func finish() {
    completion?.resume(returning: Data())
    completion = nil
  }
}

@MainActor struct MediaImportTests {
  private let session = CommunitySession(accountID: 7, token: "test", sessionID: "current")

  @Test(arguments: [EditorMediaFile.Kind.video, .audio])
  func importedFilesKeepTextAndResolveBeforePublishing(kind: EditorMediaFile.Kind) async throws {
    let file = EditorMediaFile(id: UUID(), kind: kind)
    let remote = try #require(URL(string: "https://api.getfriend.ly/files/download/12/hash"))
    let state = MediaTransfer()
    let model = makeModel(file: file, state: state)
    model.setSelection(NSRange(location: 2, length: 0))
    await model.importMedia(.file(remote))
    #expect(model.mode == .editor)
    #expect(!model.canPublish)
    #expect(!CommunityEditorViewModel.isPublishable(model.markdown))
    #expect(model.markdown.contains(file.placeholder))
    let position = model.selection
    await state.finish(remote)
    try await waitFor { model.canPublish }
    #expect(model.selection == position)
    #expect(model.markdown.hasPrefix("AB\n\n<" + kind.rawValue))
    #expect(model.markdown.hasSuffix("\n\nCD"))
    #expect(model.markdown.contains(remote.absoluteString))
    #expect(!model.markdown.contains(EditorMediaFile.prefix))
    model.undo()
    #expect(model.markdown == "ABCD")
    model.redo()
    #expect(model.markdown.contains(remote.absoluteString))
    #expect(await state.count == 1)
  }

  @Test(arguments: ["\n", "\n\n", "\r\n\r\n", ""])
  func repeatedSourceMediaKeepsOneTransfer(separator: String) async throws {
    let file = EditorMediaFile(id: UUID(), kind: .video)
    let remote = try #require(URL(string: "https://example.org/movie.mp4"))
    let state = MediaTransfer()
    let source = "# 👋\n\n" + file.placeholder + separator + file.placeholder
    let model = makeModel(file: file, state: state, source: source)
    model.mode = .source
    #expect(!CommunityEditorViewModel.isPublishable(source))
    #expect(!model.canPublish)
    await state.finish(remote)
    try await waitFor { model.canPublish }
    let resolved = file.placeholder.replacingOccurrences(
      of: EditorMediaFile.prefix + file.id.uuidString,
      with: remote.absoluteString
    )
    #expect(model.markdown == "# 👋\n\n" + resolved + separator + resolved)
    #expect(await state.count == 1)
  }

  @Test func switchingModesWhileUploadingKeepsOneAttachment() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .video)
    let state = MediaTransfer()
    let remote = try #require(URL(string: "https://example.org/video.mp4"))
    let model = makeModel(file: file, state: state, source: file.placeholder)
    model.mode = .source
    let source = "👋\n\n" + file.placeholder
    model.loadSource(source)
    model.mode = .editor
    #expect(!model.sourceOnly)
    #expect(!model.canPublish)
    await state.finish(remote)
    try await waitFor { model.canPublish }
    model.mode = .source
    let tag = "<video src=\"https://example.org/video.mp4\" controls></video>"
    #expect(model.markdown == "👋\n\n" + tag + "\n")
    #expect(await state.count == 1)
  }

  @Test func wrappedMediaWaitsForBothAddressesWithoutChangingTheExample() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .audio)
    let state = MediaTransfer()
    let remote = try #require(URL(string: "https://example.org/file.mp3"))
    let sample = "<!-- " + file.placeholder + " -->"
    let source = "<div>\n" + file.placeholder + "\n" + sample + "\n" + file.placeholder + "\n</div>"
    let model = makeModel(file: file, state: state, source: source)
    #expect(!model.canPublish)
    #expect(model.pendingMedia.map(\.file) == [file])
    await state.finish(remote)
    try await waitFor { model.canPublish }
    let tag = "<audio src=\"https://example.org/file.mp3\" controls></audio>"
    #expect(model.markdown == "<div>\n" + tag + "\n" + sample + "\n" + tag + "\n</div>")
    #expect(await state.count == 1)
  }

  @Test func nestedMediaResolvesOnlySourceAttributes() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .audio)
    let state = MediaTransfer()
    let url = try #require(URL(string: "https://example.org/song.mp3"))
    let local = EditorMediaFile.prefix + file.id.uuidString
    let prefix = "<div>👋 <audio title='\(local) >' src='"
    let suffix = "' controls></audio></div>"
    let source = prefix + local + suffix
    let model = makeModel(file: file, state: state, source: source)
    #expect(!CommunityEditorViewModel.isPublishable(source))
    #expect(!model.canPublish)
    await state.finish(url)
    try await waitFor { model.canPublish }
    #expect(model.markdown == prefix + url.absoluteString + suffix)
  }

  @Test func literalMediaExamplesDoNotStartUploads() {
    let sample = EditorMediaFile(id: UUID(), kind: .audio).placeholder
    let sources = [
      "`" + sample + "`",
      "<!-- " + sample + " -->",
      "<pre>" + sample + "</pre>",
      "<div title='" + sample + "'></div>",
    ]
    for source in sources {
      #expect(CommunityEditorViewModel.isPublishable(source))
    }
  }

  @Test func resolvingSourceMediaPreservesIdenticalCodeSampleAndCaret() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .video)
    let remote = try #require(URL(string: "https://example.org/clip.mp4"))
    let state = MediaTransfer()
    let sample = "~~~html\n" + file.placeholder + "\n~~~"
    let source = "# Header\n\n" + file.placeholder + "\n\n" + sample
    let model = makeModel(file: file, state: state, source: source)
    model.sourceSelection = NSRange(location: source.utf16.count, length: 0)
    #expect(!model.canPublish)
    #expect(CommunityEditorViewModel.isPublishable(sample))
    await state.finish(remote)
    try await waitFor { model.canPublish }
    #expect(model.markdown.hasSuffix(sample))
    #expect(model.markdown.contains(remote.absoluteString))
    #expect(model.sourceSelection?.location == model.markdown.utf16.count)
  }

  @Test func lastRemovalCancelsTheTransferAndUndoRestartsIt() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .audio)
    let attempts = Mutex(0)
    let url = try #require(URL(string: "https://example.org/uploaded.mp3"))
    let state = withDependencies {
      $0[EditorMediaService.self].stage = { _, _ in file }
      $0[EditorMediaService.self].upload = { _, _, _ in
        let first = attempts.withLock { count in
          count += 1
          return count == 1
        }
        if first { try await Task.sleep(for: .seconds(30)) }
        return .init(url: url)
      }
    } operation: { CommunityEditorViewModel() }
    state.start(session: session)
    await state.importMedia(.file(url))
    try await waitFor { attempts.withLock { $0 } == 1 }
    state.undo()
    #expect(state.markdown.isEmpty)
    state.redo()
    try await waitFor { state.canPublish }
    #expect(state.markdown.contains(url.absoluteString))
    #expect(attempts.withLock { $0 } == 2)
  }

  @Test func returningToAnOldPlaceholderUsesAlreadyUploadedFile() async throws {
    let transfer = MediaTransfer()
    let file = EditorMediaFile(id: UUID(), kind: .audio)
    let model = makeModel(file: file, state: transfer, source: file.placeholder)
    let upload = try #require(model.pendingMedia.first)
    model.loadSource("Removed")
    let remote = try #require(URL(string: "https://example.org/song.mp3"))
    await transfer.finish(remote)
    try await waitFor { upload.published != nil }
    model.loadSource(file.placeholder)
    try await waitFor { model.canPublish }
    #expect(model.markdown.contains(remote.absoluteString))
    #expect(await transfer.count == 1)
  }

  @Test func markdownInsertionTracksChangesWhilePickerReadsFile() async throws {
    let selection = ImportSelection()
    let file = EditorMediaFile(id: UUID(), kind: .video)
    let remote = try #require(URL(string: "https://example.org/clip.mp4"))
    let model = withDependencies {
      $0[EditorMediaService.self].stage = { _, _ in
        _ = await selection.data()
        return file
      }
      $0[EditorMediaService.self].upload = { _, _, _ in .init(url: remote) }
    } operation: { CommunityEditorViewModel(source: "BeforeAfter") }
    model.start(session: session)
    model.mode = .source
    model.sourceSelection = NSRange(location: 6, length: 0)
    let task = Task { await model.importMedia(.file(remote)) }
    await selection.started()
    model.loadSource("👋 BeforeAfter")
    await selection.finish()
    await task.value
    try await waitFor { model.canPublish }
    #expect(model.markdown.hasPrefix("👋 Before\n\n<video"))
    #expect(model.markdown.hasSuffix("\n\nAfter"))
  }

  @Test func reopeningDraftResumesMediaAndRetriesFailedTransfer() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .audio)
    let remote = try #require(
      URL(string: "https://api.getfriend.ly/files/download/1/audio?name=a.mp3"))
    let state = MediaTransfer()
    let model = makeModel(file: file, state: state, source: file.placeholder)
    let media = try #require(model.text.attribute(
      .attachment, at: 0, effectiveRange: nil) as? MediaAttachment)
    let upload = try #require(media.upload)
    await state.finish(nil)
    try await waitFor { if case .failed = upload.phase { return true }; return false }
    #expect(!model.canPublish)
    upload.start()
    await state.finish(remote)
    try await waitFor { model.canPublish }
    #expect(model.markdown.contains(remote.absoluteString))
    #expect(await state.count == 2)
  }

  @Test func removingMediaDuringTransferDoesNotBringItBack() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .video)
    let state = MediaTransfer()
    let url = try #require(URL(string: "https://example.org/video.mp4"))
    let model = makeModel(file: file, state: state)
    await model.importMedia(.file(url))
    let block = try #require(model.text.attribute(
      .attachment, at: 0, effectiveRange: nil) as? MediaAttachment)
    let upload = try #require(block.upload)
    model.undo()
    await state.finish(url)
    try await waitFor { upload.published != nil }
    #expect(model.markdown == "ABCD")
    #expect(model.canPublish)
  }

  @Test func pendingMediaClipboardRoundTripSharesTransferAfterMoveAndUndo() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .video)
    let transfer = MediaTransfer()
    let remote = try #require(URL(string: "https://example.org/clip.mp4"))
    let model = makeModel(file: file, state: transfer, source: file.placeholder + "\n\nAfter")
    let original = try #require(model.text.attribute(.attachment, at: 0, effectiveRange: nil)
      as? MediaAttachment)
    let fragment = PhotoFragment(NSAttributedString(attachment: original))
    let data = try #require(fragment.encodedData(maximumBytes: PhotoFragment.maximumEncodedBytes))
    let decoded = try JSONDecoder().decode(PhotoFragment.self, from: data)
    let pasted = try #require(decoded.attributedText()?.attribute(
      .attachment, at: 0, effectiveRange: nil) as? MediaAttachment)
    model.moveBlock(original, to: model.text.length)
    model.bindMedia(pasted)
    let upload = try #require(original.upload)
    #expect(pasted.upload === upload)
    model.undo()
    await transfer.finish(remote)
    try await waitFor { model.canPublish && pasted.markdown.contains(remote.absoluteString) }
    #expect(model.markdown.contains(remote.absoluteString))
    #expect(await transfer.count == 1)
  }

  @Test func movingPendingMediaAndUndoPreservesItsTransfer() async throws {
    let file = EditorMediaFile(id: UUID(), kind: .audio)
    let transfer = MediaTransfer()
    let remote = try #require(URL(string: "https://example.org/song.mp3"))
    let model = makeModel(file: file, state: transfer, source: file.placeholder + "\n\nAfter")
    let block = try #require(model.text.attribute(.attachment, at: 0, effectiveRange: nil)
      as? MediaAttachment)
    model.moveBlock(block, to: model.text.length)
    #expect(model.markdown.hasPrefix("After"))
    model.undo()
    #expect(model.markdown.hasPrefix(file.placeholder))
    await transfer.finish(remote)
    try await waitFor { model.canPublish }
    #expect(model.markdown.contains(remote.absoluteString))
    #expect(await transfer.count == 1)
  }

  @Test func concurrentMediaCompletionsResolveBothInDocumentOrder() async throws {
    let first = EditorMediaFile(id: UUID(), kind: .video)
    let second = EditorMediaFile(id: UUID(), kind: .audio)
    let video = try #require(URL(string: "https://example.org/clip.mp4"))
    let audio = try #require(URL(string: "https://example.org/song.mp3"))
    let firstTransfer = MediaTransfer()
    let secondTransfer = MediaTransfer()
    let model = withDependencies {
      $0[EditorMediaService.self].upload = { file, _, _ in
        let transfer = file == first ? firstTransfer : secondTransfer
        return try await .init(url: transfer.transfer())
      }
    } operation: {
      CommunityEditorViewModel(source: first.placeholder + "\n\n" + second.placeholder)
    }
    model.start(session: session)
    await secondTransfer.finish(audio)
    try await waitFor { model.markdown.contains(audio.absoluteString) }
    #expect(!model.canPublish)
    await firstTransfer.finish(video)
    try await waitFor { model.canPublish }
    let firstRange = try #require(model.markdown.range(of: video.absoluteString))
    let secondRange = try #require(model.markdown.range(of: audio.absoluteString))
    #expect(firstRange.lowerBound < secondRange.lowerBound)
    #expect(await firstTransfer.count == 1)
    #expect(await secondTransfer.count == 1)
  }
}

private extension MediaImportTests {
  private func makeModel(
    file: EditorMediaFile, state: MediaTransfer, source: String = "ABCD"
  ) -> CommunityEditorViewModel {
    let model = withDependencies {
      $0[EditorMediaService.self].stage = { _, _ in file }
      $0[EditorMediaService.self].upload = { _, _, progress in
        progress(.uploading(0.25))
        return try await .init(url: state.transfer())
      }
    } operation: { CommunityEditorViewModel(source: source) }
    model.start(session: session)
    return model
  }

  private func waitFor(_ condition: () -> Bool) async throws {
    for _ in 0..<100 {
      if condition() { return }
      try await Task.sleep(for: .milliseconds(10))
    }
    try #require(condition())
  }
}

private actor MediaTransfer {
  private var pending: CheckedContinuation<URL?, Never>?
  private(set) var count = 0

  func transfer() async throws -> URL {
    count += 1
    let value = await withCheckedContinuation { pending = $0 }
    guard let value else { throw EditorMediaError.missing }
    return value
  }

  func finish(_ value: URL?) async {
    for _ in 0..<100 where pending == nil { try? await Task.sleep(for: .milliseconds(10)) }
    pending?.resume(returning: value)
    pending = nil
  }
}
