import AudioPlayerFeature
import CommunityMarkdownService
import CoreText
import Foundation
import FriendlyUIKit
import ImageService
import NukeUI
import PhotoViewerFeature
import SwiftUI
import VideoPlayerFeature

package struct MarkdownMediaView: View {
  private let media: MarkdownMedia

  package init(media: MarkdownMedia) {
    self.media = media
  }

  package var body: some View {
    if media.url.scheme == "friendly-media" {
      ProgressView()
    } else if media.kind == .audio {
      InlineAudioView(media: media)
    } else {
      VideoPlayerView(media: media)
    }
  }
}

@Observable private final class PhotoFrames {
  var presented: UUID?
  @ObservationIgnored var values: [UUID: CGRect] = [:]
}

public struct MarkdownPreview: View {
  @State private var frames = PhotoFrames()
  private let document: MarkdownDocument?
  private let source: String
  private let gallery: MarkdownDocument?
  private let highlightsMention: @MainActor (String) -> Bool
  private let onMentionTapped: ((String) -> Void)?

  public init(
    source: String,
    allowsImageViewing: Bool = false
  ) {
    self.onMentionTapped = nil
    self.highlightsMention = { _ in false }
    self.source = source
    self.document = try? MarkdownDocument(source: source)
    gallery = allowsImageViewing ? document : nil
  }

  public init(
    document: MarkdownDocument,
    allowsImageViewing: Bool = false,
    photoDocument: MarkdownDocument? = nil,
    highlightsMention: @escaping @MainActor (String) -> Bool = { _ in false },
    onMentionTapped: ((String) -> Void)? = nil
  ) {
    self.onMentionTapped = onMentionTapped
    self.highlightsMention = highlightsMention
    self.source = ""
    gallery = allowsImageViewing ? photoDocument ?? document : nil
    self.document = document
  }

  public var body: some View {
    contentView()
  }
}

private extension MarkdownPreview {

  private func contentView() -> some View {
    Group {
      if let document {
        MarkdownBlocksView(blocks: document.blocks)
          .environment(\.markdownMentionTapped, onMentionTapped)
      } else {
        Text(verbatim: source)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .environment(\.markdownGallery, gallery)
    .environment(\.markdownPhotoFrames, frames)
    .environment(\.markdownHighlightsMention, highlightsMention)
  }
}

package enum MarkdownQuoteStyle {
  package static let indent: CGFloat = 14
  package static let width: CGFloat = 3
  package static let radius: CGFloat = 2
}

private struct MarkdownBlocksView: View {
  let blocks: [MarkdownDocument.Block]
  var body: some View {
    contentView()
  }
}

private extension MarkdownBlocksView {

  @ViewBuilder
  private func contentView() -> some View {
    VStack(alignment: .leading, spacing: Constants.blockSpacing) {
      ForEach(blocks) { block in
        MarkdownBlockView(block: block)
      }
    }
  }
}

private struct MarkdownBlockView: View {
  let block: MarkdownDocument.Block

  var body: some View {
    contentView()
  }
}

private extension MarkdownBlockView {

  @ViewBuilder
  private func contentView() -> some View {
    switch block.kind {
    case let .paragraph(content):
      MarkdownInlineView(content: content)
    case let .heading(level, content):
      MarkdownInlineView(content: content)
        .font(
          level == Constants.titleLevel
            ? .title.bold() : level == Constants.subtitleLevel ? .title2.bold() : .headline
        )
        .accessibilityAddTraits(.isHeader)
    case let .quote(blocks):
      quoteView(blocks)
    case let .list(items):
      listView(items)
    case let .code(language, text):
      ReadOnlyCode(language: language, text: text, originalCode: block.originalCode)
        .frame(maxWidth: .infinity)
    case let .table(table):
      MarkdownTableView(table: table)
    case .divider:
      Divider()
    case let .unsupported(source):
      unsupportedView(source)
    }
  }

  private func quoteView(_ blocks: [MarkdownDocument.Block]) -> some View {
    MarkdownBlocksView(blocks: blocks)
      .padding(.leading, MarkdownQuoteStyle.indent)
      .overlay(alignment: .leading) {
        RoundedRectangle(cornerRadius: MarkdownQuoteStyle.radius)
          .fill(.tertiary).frame(width: MarkdownQuoteStyle.width)
      }
  }

  @ViewBuilder
  private func listView(_ items: [MarkdownDocument.ListItem]) -> some View {
    VStack(alignment: .leading, spacing: Constants.itemSpacing) {
      ForEach(items) { item in
        listItemView(item)
      }
    }
  }

  @ViewBuilder
  private func listItemView(_ item: MarkdownDocument.ListItem) -> some View {
    HStack(alignment: .top, spacing: Constants.itemSpacing) {
      if let checked = item.checked {
        Image(systemName: checked ? Constants.checked : Constants.unchecked)
          .accessibilityLabel(
            checked
              ? .markdownChecked
              : .markdownUnchecked)
      } else {
        Text(item.marker).foregroundStyle(.secondary)
      }
      MarkdownBlocksView(blocks: item.blocks)
    }
  }

  @ViewBuilder
  private func unsupportedView(_ source: String) -> some View {
    VStack(alignment: .leading, spacing: Constants.captionSpacing) {
      Text(.markdownHtml).font(
        .caption
      ).foregroundStyle(.secondary)
      Text(verbatim: source).font(.body.monospaced())
    }
  }
}

private struct MarkdownInlineView: View {
  @Environment(\.font) private var font
  @Environment(\.fontResolutionContext) private var fontContext
  @Environment(\.markdownHighlightsMention) private var highlightsMention
  @Environment(\.selectsMarkdownText) private var selectable
  @Environment(\.markdownMentionTapped) private var onMentionTapped
  @Environment(\.openURL) private var openURL
  private let content: [MarkdownInlineContent]

  init(content: [MarkdownDocument.Inline]) { self.content = MarkdownInlineContent.make(content) }

  var body: some View {
    contentView()
  }
}

private extension MarkdownInlineView {

  @ViewBuilder
  private func contentView() -> some View {
    VStack(alignment: .leading, spacing: Constants.itemSpacing) {
      ForEach(content) { inline in
        inlineView(inline)
      }
    }
    .padding(.top, firstLineTopInset)
  }

  @ViewBuilder
  private func inlineView(_ inline: MarkdownInlineContent) -> some View {
    switch inline.kind {
    case let .text(runs):
      if selectable {
        SelectableMarkdownText(
          runs: runs,
          highlights: highlightsMention,
          onMentionTapped: onMentionTapped
        )
      } else {
        staticText(runs)
      }
    case let .media(media):
      MarkdownMediaView(media: media)
    case let .image(photo, alt, width, height):
      MarkdownImageView(photo: photo, alt: alt, width: width, height: height)
    }
  }

  @ViewBuilder
  private func staticText(_ runs: [MarkdownDocument.Inline.Kind]) -> some View {
    let text = paragraphText(runs).fixedSize(horizontal: false, vertical: true)
    if runs.contains(where: { if case .mention = $0 { true } else { false } }) {
      text.lineSpacing(Constants.mentionLineSpacing)
        .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
          MentionHitTargets(layouts: layouts) { target in
            if let onMentionTapped { onMentionTapped(target.id) }
            else if let url = target.link { openURL(url) }
          }
        }
    } else {
      text
    }
  }

  private func paragraphText(_ runs: [MarkdownDocument.Inline.Kind]) -> Text {
    runs.reduce(Text(verbatim: "")) { result, run in
      switch run {
      case let .text(value):
        return Text("\(result)\(Text(value))")
      case let .mention(name, entityID):
        let pill = MentionAttachment(
          name,
          highlighted: highlightsMention(entityID),
          font: font ?? .body,
          context: fontContext
        )
        let target = MentionTarget(id: entityID, label: String(name.characters), link: name.link)
        let interactive = onMentionTapped != nil || name.link != nil
        let text = interactive ? pill.text.customAttribute(target) : pill.text
        return Text("\(result)\(text)")
      case .media, .image:
        return result
      }
    }
  }

  private var firstLineTopInset: CGFloat {
    guard let first = content.first, first.kind.isImage else { return Constants.zero }
    let resolved = (font ?? .body).resolve(in: fontContext).ctFont
    return max(Constants.zero, CTFontGetAscent(resolved) - CTFontGetCapHeight(resolved))
  }
}

private struct MarkdownImageView: View {
  @Environment(\.markdownPhotoFrames) private var frames
  @Environment(\.markdownGallery) private var gallery
  @Environment(\.markdownImageLayoutCache) private var layoutCache
  @State private var selectedImage: PresentedImage?
  let photo: MarkdownDocument.Photo?
  private var url: URL? { photo?.url }
  let alt: String
  var width: Double? = nil
  var height: Double? = nil

  private struct PresentedImage: Identifiable {
    let id: UUID
    let photos: [MarkdownDocument.Photo]
    let image: UIImage
    let sourceFrames: [UUID: CGRect]
  }

  var body: some View {
    contentView()
  }
}

private extension MarkdownImageView {
  @ViewBuilder
  private func contentView() -> some View {
    Group {
      if let url {
        remoteImageView(url)
      } else {
        Label { alt.isEmpty ? Text(.markdownImageUnavailable) : Text(alt) } icon: { Image(systemName: Constants.image) }
        .frame(maxWidth: .infinity, minHeight: Constants.emptyImageHeight)
      }
    }
    .fullScreenCover(item: $selectedImage) { selected in
      MarkdownPhotoGallery(
        photos: selected.photos,
        selectedID: selected.id,
        image: selected.image,
        sourceFrames: selected.sourceFrames,
        onPageChange: { frames?.presented = $0 },
        onClose: {
          frames?.presented = nil
          selectedImage = nil
        }
      )
    }
  }

  private func remoteImageView(_ url: URL) -> some View {
    LazyImage(url: url) { state in
      let svg = state.imageContainer?.userInfo[.init(SVGImage.metadataKey)] as? SVGImage
      let size = svg?.size ?? state.imageContainer?.image.size
      let radius = svg == nil ? Constants.cornerRadius : Constants.zero
      MarkdownImageLayout(intrinsicSize: size ?? layoutCache?.size(for: url), maximumHeight: Constants.imageHeight,
                          width: width, height: height) {
        imagePhaseView(state)
      }
      .background {
        if svg == nil { RoundedRectangle(cornerRadius: radius).fill(.quaternary) }
      }
      .clipShape(.rect(cornerRadius: radius))
      .onChange(of: size, initial: true) {
        if let size { layoutCache?.record(size: size, for: url) }
      }
    }
    .frame(maxHeight: Constants.imageHeight)
    .accessibilityLabel(alt.isEmpty ? Text(.markdownImage) : Text(alt))
  }

  @ViewBuilder
  private func imagePhaseView(_ state: LazyImageState) -> some View {
    if let svg = state.imageContainer?.userInfo[.init(SVGImage.metadataKey)] as? SVGImage {
      SVGWebView(data: svg.data).accessibilityLabel(alt.isEmpty ? Text(.markdownImage) : Text(alt))
    } else if let image = state.image {
      if let gallery, let photo, let original = state.imageContainer?.image {
        Button {
          var transaction = Transaction(animation: nil)
          transaction.disablesAnimations = true
          withTransaction(transaction) {
            frames?.presented = photo.id
            selectedImage = PresentedImage(
              id: photo.id,
              photos: gallery.photos,
              image: original,
              sourceFrames: frames?.values ?? [:]
            )
          }
        } label: {
          loadedImageView(image)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
              frames?.values[photo.id] = $0
            }
            .onDisappear { frames?.values[photo.id] = nil }
            .opacity(frames?.presented == photo.id ? Constants.hidden : Constants.visible)
        }
        .buttonStyle(.plain)
        .accessibilityHint(.markdownOpenImage)
      } else {
        loadedImageView(image)
      }
    } else if state.error != nil {
      Label { alt.isEmpty ? Text(.markdownImageUnavailable) : Text(alt) } icon: { Image(systemName: Constants.imageError) }
    } else {
      ProgressView().frame(
        maxWidth: .infinity,
        minHeight: url.flatMap { layoutCache?.size(for: $0) } == nil ? Constants.loadingHeight : nil)
    }
  }

  private func loadedImageView(_ image: Image) -> some View {
    image.resizable().scaledToFit()
  }
}

private struct MarkdownTableView: View {
  let table: MarkdownDocument.Table

  var body: some View {
    contentView()
  }
}

private extension MarkdownTableView {

  @ViewBuilder
  private func contentView() -> some View {
    ScrollView(.horizontal) {
      tableGridView()
        .background(Constants.tableBackground, in: .rect(cornerRadius: Constants.cornerRadius))
        .clipShape(.rect(cornerRadius: Constants.cornerRadius))
    }
  }

  private func horizontalAlignment(at index: Int) -> HorizontalAlignment {
    guard table.alignments.indices.contains(index) else { return .leading }
    switch table.alignments[index] {
    case .leading: return .leading
    case .center: return .center
    case .trailing: return .trailing
    }
  }

  private func alignment(at index: Int) -> Alignment {
    Alignment(horizontal: horizontalAlignment(at: index), vertical: .top)
  }

  @ViewBuilder
  private func tableGridView() -> some View {
    Grid(alignment: .topLeading, horizontalSpacing: Constants.zero, verticalSpacing: Constants.zero)
    {
      ForEach(table.rows) { row in
        if row.id != table.rows.first?.id {
          Divider()
            .gridCellUnsizedAxes(.horizontal)
        }
        GridRow(alignment: .top) {
          ForEach(Array(row.cells.enumerated()), id: \.offset) { index, content in
            MarkdownInlineView(content: content)
              .fontWeight(row.id == Constants.headerRow ? .semibold : .regular)
              .frame(
                minWidth: Constants.cellMinWidth, maxWidth: Constants.cellMaxWidth,
                alignment: alignment(at: index)
              )
              .padding(Constants.cellPadding)
              .background {
                Rectangle().fill(
                  row.id == Constants.headerRow ? Constants.headerBackground : .clear)
              }
              .gridColumnAlignment(horizontalAlignment(at: index))
          }
        }
      }
    }
  }
}

private extension EnvironmentValues {
  @Entry var markdownPhotoFrames: PhotoFrames?
  @Entry var markdownGallery: MarkdownDocument?
  @Entry var markdownHighlightsMention: @MainActor (String) -> Bool = { _ in false }
  @Entry var markdownMentionTapped: ((String) -> Void)? = nil
}

private enum Constants {
  static let mentionLineSpacing: CGFloat = 5
  static let visible: Double = 1
  static let hidden: Double = 0
  static let zero: CGFloat = 0
  static let blockSpacing: CGFloat = 14
  static let itemSpacing: CGFloat = 8
  static let captionSpacing: CGFloat = 4
  static let cellPadding: CGFloat = 12
  static let cornerRadius: CGFloat = 12
  static let loadingHeight: CGFloat = 120
  static let imageHeight: CGFloat = 320
  static let emptyImageHeight: CGFloat = 100
  static let cellMinWidth: CGFloat = 80
  static let cellMaxWidth: CGFloat = 220
  static let headerRow = 0
  static let titleLevel = 1
  static let subtitleLevel = 2
  static let headerBackground = Color.primary.opacity(0.06)
  static let tableBackground = Color.primary.opacity(0.04)
  static let checked = "checkmark.square"
  static let unchecked = "square"
  static let imageError = "photo.badge.exclamationmark"
  static let image = "photo"
}
