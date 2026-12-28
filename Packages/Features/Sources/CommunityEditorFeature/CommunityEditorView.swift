import CommunityMarkdownFeature
import CommunityMarkdownService
import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

public struct CommunityEditorView: View {
  @Bindable private var viewModel: CommunityEditorViewModel
  private let autofocus: Bool
  private typealias Mode = CommunityEditorViewModel.Mode
  private var mode: Mode { viewModel.mode }
  @Environment(\.openURL) private var openURL
  @State private var pickedMovie: PhotosPickerItem?
  @State private var pickedFile: URL?
  @State private var pickedPhotos: [PhotosPickerItem] = []
  public init(viewModel: CommunityEditorViewModel, autofocus: Bool = true) {
    self.viewModel = viewModel
    self.autofocus = autofocus
  }

  public var body: some View {
    contentView()
  }
}

private extension CommunityEditorView {
  private func contentView() -> some View {
    mediaImportView()
      .task(id: pickedPhotos) {
        guard !pickedPhotos.isEmpty else { return }
        let items = pickedPhotos
        await viewModel.importPhotos(items)
        pickedPhotos = []
      }
      .alert(.editorLink, isPresented: sourceLinkPresented) {
        addressField($viewModel.linkAddress)
        Button(.editorInsertBlock, action: viewModel.insertSourceLink)
          .disabled(!viewModel.canSaveLink)
        Button(.commonCancel, role: .cancel) {}
      }
      .alert(mediaTitle, isPresented: mediaPresented, presenting: viewModel.mediaPrompt) { prompt in
        mediaActions(prompt)
      }
      .alert(.editorPhotoImportError, isPresented: photoErrorPresented) {
        Button(.commonOk, role: .cancel, action: viewModel.dismissPhotoError)
      }
      .alert(.editorLink, isPresented: linkEditorPresented, presenting: viewModel.linkEdit) { draft in
        linkEditorActions(draft)
      } message: { draft in
        if draft.title.isEmpty { Text(.editorLinkHint) } else { Text(verbatim: draft.title) }
      }
  }

  private func presented(_ item: CommunityEditorViewModel.Destination) -> Binding<Bool> {
    Binding(
      get: { viewModel.destination == item },
      set: { presented in
        if presented { viewModel.destination = item }
        else if viewModel.destination == item { viewModel.destination = nil }
      }
    )
  }

  private func mediaImportView() -> some View {
    editorLifecycleView()
      .photosPicker(
        isPresented: presented(.videoLibrary), selection: $pickedMovie,
        matching: .videos, preferredItemEncoding: .current
      )
      .fileImporter(isPresented: presented(.files), allowedContentTypes: [.movie, .audio]) { result in
        switch result {
        case let .success(url): pickedFile = url
        case .failure: viewModel.mediaError = .editorMediaInvalid
        }
      }
      .task(id: pickedFile) {
        guard let pickedFile else { return }
        await viewModel.importMedia(.file(pickedFile))
        self.pickedFile = nil
      }
      .task(id: pickedMovie) {
        guard let pickedMovie else { return }
        await viewModel.importMedia(.library(pickedMovie))
        self.pickedMovie = nil
      }
      .alert(
        Text(viewModel.mediaError ?? .editorMediaInvalid),
        isPresented: Binding(
          get: { viewModel.mediaError != nil },
          set: { if !$0 { viewModel.mediaError = nil } })
      ) { Button(.commonOk, role: .cancel) {} }
  }

  private func editorLifecycleView() -> some View {
    editorLayout()
      .safeAreaBar(edge: .bottom) {
        if mode == .source || !viewModel.sourceOnly {
          formattingBar()
        }
      }
      .toolbar { toolbarContent() }
      .onChange(of: mode) { viewModel.prepareForModeChange() }
  }

  private func editorLayout() -> some View {
    VStack(spacing: Constants.contentSpacing) {
      modePickerView()
        .pickerStyle(.segmented)
        .padding(.horizontal)
      editorModeView()
      if mode == .source || viewModel.sourceOnly {
        ForEach(viewModel.pendingMedia, id: \.file) { upload in
          EditorMediaStatus(upload: upload)
            .padding(.horizontal, Constants.contentSpacing)
        }
      }
      characterCountView()
    }
  }

  @ViewBuilder
  private func characterCountView() -> some View {
    if viewModel.utf16Count >= Constants.counterThreshold {
      Text(.editorCharacterCount(viewModel.utf16Count, viewModel.characterLimit))
        .font(.caption.monospacedDigit())
        .foregroundStyle(
          viewModel.utf16Count > viewModel.characterLimit ? Constants.error : Constants.secondary)
    }
  }

  private var mediaTitle: LocalizedStringResource {
    viewModel.mediaPrompt?.attachment == .audio ? .editorAudioLink : .editorVideoLink
  }

  private var sourceLinkPresented: Binding<Bool> {
    Binding(
      get: { viewModel.sourceLinkRange != nil },
      set: { if !$0 { viewModel.sourceLinkRange = nil } }
    )
  }

  private var mediaPresented: Binding<Bool> {
    Binding(get: { viewModel.mediaPrompt != nil }, set: { if !$0 { viewModel.mediaPrompt = nil } })
  }

  private var photoErrorPresented: Binding<Bool> {
    Binding(get: { viewModel.photoError != nil }, set: { if !$0 { viewModel.dismissPhotoError() } })
  }

  private var linkEditorPresented: Binding<Bool> {
    Binding(get: { viewModel.linkEdit != nil }, set: { if !$0 { viewModel.cancelLinkEditing() } })
  }

  @ViewBuilder
  private func mediaActions(_ prompt: CommunityEditorViewModel.MediaPrompt) -> some View {
    @Bindable var prompt = prompt
    addressField($prompt.address)
    Button(.editorInsertBlock) { viewModel.insertMedia(prompt) }
      .disabled(prompt.markup == nil)
    Button(.commonCancel, role: .cancel) {}
  }

  private func addressField(_ value: Binding<String>) -> some View {
    TextField(.editorLinkPlaceholder, text: value)
      .keyboardType(.URL)
      .textInputAutocapitalization(.never)
      .autocorrectionDisabled()
  }

  @ViewBuilder
  private func linkEditorActions(_ draft: CommunityEditorViewModel.LinkEdit) -> some View {
    addressField($viewModel.linkAddress)
    Button(.editorApply) { viewModel.saveLink(draft) }
      .disabled(!viewModel.canSaveLink)
    if let url = draft.originalURL {
      Button(.editorOpenLink) { openURL(url) }
      Button(.editorRemoveLink, role: .destructive) { viewModel.removeLink(draft) }
    }
    Button(.commonCancel, role: .cancel, action: viewModel.cancelLinkEditing)
  }

  private func formattingBar() -> some View {
    formattingButtonsView()
      .buttonStyle(.plain)
      .foregroundStyle(Constants.primary)
      .symbolRenderingMode(.monochrome)
      .padding(Constants.barPadding)
      .glassEffect(in: .capsule)
      .padding(.horizontal, Constants.barInset)
      .padding(.vertical, Constants.barInset)
  }

  private func modePickerView() -> some View {
    Picker(
      .editorModeTitle,
      selection: $viewModel.mode
    ) {
      Text(
        viewModel.sourceOnly
          ? .editorModePreview
          : .editorModeEditor
      ).tag(Mode.editor)
      Text(.editorModeMarkdown).tag(Mode.source)
    }
  }

  @ViewBuilder
  private func editorModeView() -> some View {
    if mode == .editor && viewModel.sourceOnly {
      previewView()
    } else {
      let source = mode == .source
      let query = source ? viewModel.sourceMentionQuery : viewModel.focusedMentionQuery
      editorInput(suggestionHeight: query == nil ? 0 : MentionSuggestionsView.maximumHeight)
        .overlay(alignment: .top) {
          if let query {
            MentionSuggestionsView(
              model: viewModel.suggestions,
              query: query.value,
              select: source ? viewModel.selectSourceMention : viewModel.selectMention
            )
            .padding(.top, max(0, viewModel.visibleCaret.maxY))
          }
        }
    }
  }

  @ViewBuilder
  private func editorInput(suggestionHeight: CGFloat) -> some View {
    switch mode {
    case .editor:
      PhotoTextView(
        model: viewModel,
        autofocus: autofocus && viewModel.mediaPrompt == nil,
        suggestionHeight: suggestionHeight
      )
    case .source:
      MarkdownSourceTextView(model: viewModel, suggestionHeight: suggestionHeight)
        .padding(.horizontal, Constants.contentSpacing)
    }
  }

  private func previewView() -> some View {
    ScrollView {
      if let document = viewModel.previewDocument {
        MarkdownPreview(document: document, highlightsMention: viewModel.highlightsMention)
      } else {
        Text(verbatim: viewModel.markdown)
      }
    }
    .contentMargins(.horizontal, Constants.previewHorizontalInset, for: .scrollContent)
    .contentMargins(.vertical, Constants.previewVerticalInset, for: .scrollContent)
  }

  private func formattingButtonsView() -> some View {
    HStack(spacing: Constants.zero) {
      if let block = viewModel.activeBlock, mode == .editor {
        codeTools(block)
      } else {
        if mode == .source {
          sourceTools()
        } else {
          formattingMenu()
          mentionButton()
          linkButton()
            .background(
              viewModel.isLinkSelected ? Constants.selectedBackground : .clear, in: .capsule
            )
            .accessibilityLabel(.editorAddLink)
          photoButton()
        }
        insertMenu()
      }
    }
  }

  @ViewBuilder private func codeTools(_ block: CodeAttachment) -> some View {
    Button { block.box.pair("  ", "") } label: { toolIcon(Constants.indent) }
      .accessibilityLabel(.editorIndent)
    pairButton("{", "}", label: .editorBraces, block: block)
    pairButton("(", ")", label: .editorParentheses, block: block)
    pairButton("[", "]", label: .editorBrackets, block: block)
    pairButton("\"", "\"", label: .editorQuotes, block: block)
  }

  private func pairButton(
    _ left: String, _ right: String, label: LocalizedStringResource, block: CodeAttachment
  ) -> some View {
    Button { block.box.pair(left, right) } label: { toolText(left + right) }
      .accessibilityLabel(label)
  }

  @ViewBuilder private func sourceTools() -> some View {
    sourceKey("#", .editorHeading, .heading)
    sourceKey("**", .editorBold, .bold)
    sourceKey("~~", .editorStrike, .strike)
    Menu {
      Button(.editorInlineCode, systemImage: Constants.code) {
        viewModel.applySourceCommand(.inlineCode)
      }
      Button(.editorCodeBlock, systemImage: Constants.block, action: viewModel.insertCodeBlock)
    } label: { toolIcon(Constants.code) }
    .accessibilityLabel(.editorCode)
    Button(action: viewModel.promptForSourceLink) { toolIcon(Constants.link) }
      .accessibilityLabel(.editorAddLink)
    mentionButton()
  }

  private func formattingMenu() -> some View {
    let formatting = viewModel.formatting
    return Menu {
      Section {
        styleButton(.bold, formatting: formatting)
        styleButton(.italic, formatting: formatting)
        styleButton(.strike, formatting: formatting)
      }
      Section {
        styleButton(.quote, formatting: formatting)
        styleButton(.code, formatting: formatting)
        Button(.editorCodeBlock, systemImage: Constants.block, action: viewModel.insertCodeBlock)
      }
      Section {
        Button(
          .editorClearFormatting, systemImage: Constants.clear, action: viewModel.clearFormatting)
      }
    } label: { toolIcon(Constants.formatting, active: formatting.isActive) }
    .menuOrder(.fixed)
    .accessibilityLabel(.editorFormatting)
    .accessibilityIdentifier("community.formatting")
  }

  private func styleButton(_ style: EditorTextFormat, formatting: EditorFormatting) -> some View {
    let state = formatting.state(for: style)
    return Button {
      viewModel.toggle(style)
    } label: {
      Label(title(for: style), systemImage: state == .on ? Constants.checked : symbol(for: style))
    }
    .menuActionDismissBehavior(.disabled)
    .accessibilityValue(stateTitle(state))
  }

  private func toolIcon(_ name: String, active: Bool = false) -> some View {
    Image(systemName: name)
      .font(.title3.weight(.medium))
      .foregroundStyle(active ? Color.accentColor : Color.primary)
      .frame(maxWidth: .infinity, minHeight: Constants.touchTarget)
      .contentShape(.rect)
  }

  private func toolText(_ value: String) -> some View {
    Text(verbatim: value)
      .font(.title3.monospaced().weight(.medium))
      .lineLimit(1)
      .minimumScaleFactor(Constants.minimumScale)
      .frame(maxWidth: .infinity, minHeight: Constants.touchTarget)
      .contentShape(.rect)
  }

  private func mentionButton() -> some View {
    Button(action: viewModel.insertMentionTrigger) { toolIcon(Constants.mention) }
      .accessibilityLabel(.editorMention)
      .accessibilityIdentifier("community.mention")
  }

  private func sourceKey(
    _ value: String, _ title: LocalizedStringResource, _ command: EditorSourceCommand
  ) -> some View {
    Button { viewModel.applySourceCommand(command) } label: { toolText(value) }
      .accessibilityLabel(title)
  }

  @ToolbarContentBuilder
  private func toolbarContent() -> some ToolbarContent {
    if mode == .editor && !viewModel.sourceOnly {
      ToolbarItem(placement: .topBarTrailing) {
        historyButtonsView()
      }
    }
  }

  private func historyButtonsView() -> some View {
    HStack(spacing: Constants.zero) {
      undoButton()
        .accessibilityLabel(.editorUndo)
        .accessibilityIdentifier("community.editorUndo")
        .disabled(!viewModel.canUndo)
      Divider()
        .frame(height: Constants.historyDividerHeight)
        .accessibilityHidden(true)
      redoButton()
        .accessibilityLabel(.editorRedo)
        .accessibilityIdentifier("community.editorRedo")
        .disabled(!viewModel.canRedo)
    }
    .buttonStyle(.plain)
  }

  private func insertMenu() -> some View {
    Menu {
      Section {
        Button(.editorMediaLibrary, systemImage: Constants.videoLibrary) {
          viewModel.destination = .videoLibrary
        }
        Button(.editorMediaFile, systemImage: Constants.folder) { viewModel.destination = .files }
      }
      .disabled(viewModel.isImporting)
      Button(.editorVideoLink, systemImage: Constants.video) { viewModel.prompt(for: .video) }
      Button(.editorAudioLink, systemImage: Constants.audio) { viewModel.prompt(for: .audio) }
    } label: { toolIcon(Constants.media) }
    .menuOrder(.fixed)
    .accessibilityIdentifier("community.media")
    .accessibilityLabel(.editorMedia)
  }

  private func photoButton() -> some View {
    let isImporting = viewModel.isImporting
    return PhotosPicker(selection: $pickedPhotos, maxSelectionCount: Constants.maximumSelectedPhotos, matching: .images) {
      Image(systemName: Constants.photo)
        .opacity(isImporting ? Constants.zero : 1)
        .overlay { if isImporting { ProgressView() } }
        .frame(maxWidth: .infinity, minHeight: Constants.touchTarget)
        .contentShape(.rect)
    }
    .disabled(!viewModel.canInsertPhoto)
    .accessibilityLabel(.editorAddPhoto)
    .accessibilityIdentifier("community.addPhoto")
    .contextMenu { photoActions() }
  }

  @ViewBuilder
  private func photoActions() -> some View {
    if viewModel.selectedPhotoID != nil {
      Button(.editorPhotoMoveStart) { viewModel.movePhoto(to: .start) }
      Button(.editorPhotoMoveDown) { viewModel.movePhoto(to: .afterParagraph) }
      Button(.editorPhotoMoveEnd) { viewModel.movePhoto(to: .end) }
      Button(.editorPhotoRemove, role: .destructive, action: viewModel.removePhoto)
    }
  }

  private func symbol(for format: CommunityEditorViewModel.Format) -> String {
    switch format {
    case .bold: Constants.bold
    case .italic: Constants.italic
    case .strike: Constants.strike
    case .quote: Constants.quote
    case .code: Constants.code
    }
  }

  private func title(for format: CommunityEditorViewModel.Format) -> LocalizedStringResource {
    switch format {
    case .bold: .editorBold
    case .italic: .editorItalic
    case .strike: .editorStrike
    case .quote: .editorQuote
    case .code: .editorCode
    }
  }

  private func stateTitle(_ state: CommunityEditorViewModel.FormatState) -> LocalizedStringResource {
    switch state {
    case .on: .editorOn
    case .off: .editorOff
    case .mixed: .editorMixed
    }
  }

  private func linkButton() -> some View {
    Button {
      viewModel.editLink()
    } label: {
      Image(systemName: Constants.link)
        .frame(maxWidth: .infinity, minHeight: Constants.touchTarget)
        .contentShape(.rect)
    }
  }

  private func undoButton() -> some View {
    Button {
      viewModel.undo()
    } label: {
      Image(systemName: Constants.undo)
        .frame(width: Constants.touchTarget, height: Constants.touchTarget)
        .contentShape(.rect)
    }
  }

  private func redoButton() -> some View {
    Button {
      viewModel.redo()
    } label: {
      Image(systemName: Constants.redo)
        .frame(width: Constants.touchTarget, height: Constants.touchTarget)
        .contentShape(.rect)
    }
  }

}

private enum Constants {
  static let maximumSelectedPhotos = 10
  static let indent = "arrow.right.to.line"
  static let block = "curlybraces"
  static let formatting = "textformat"
  static let checked = "checkmark"
  static let clear = "eraser"
  static let mention = "at"
  static let folder = "folder"
  static let videoLibrary = "photo.on.rectangle"
  static let video = "video"
  static let audio = "waveform"
  static let media = "paperclip"
  static let minimumScale: CGFloat = 0.6
  static let photo = "photo.badge.plus"
  static let bold = "bold"
  static let italic = "italic"
  static let quote = "text.quote"
  static let strike = "strikethrough"
  static let code = "chevron.left.forwardslash.chevron.right"
  static let zero: CGFloat = 0
  static let contentSpacing: CGFloat = 12
  static let touchTarget: CGFloat = 44
  static let historyDividerHeight: CGFloat = 20
  static let barPadding: CGFloat = 6
  static let barInset: CGFloat = 8
  static let previewHorizontalInset: CGFloat = 17
  static let previewVerticalInset: CGFloat = 8
  static let selectedBackground = Color.primary.opacity(0.12)
  static let primary = Color.primary
  static let secondary = Color.secondary
  static let error = Color.red
  static let counterThreshold = 4000
  static let link = "link"
  static let undo = "arrow.uturn.backward"
  static let redo = "arrow.uturn.forward"
}
