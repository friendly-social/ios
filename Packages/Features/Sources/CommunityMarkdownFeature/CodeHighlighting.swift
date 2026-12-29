import CoreText
import Dependencies
import SwiftUI
import SyntaxHighlightingService
import UIKit

@MainActor package protocol CodeBlockEditing: AnyObject {
  var code: String { get set }
  var language: String { get }
  var focusOnLoad: Bool { get set }
  func began()
  func ended(original: String)
  func changed()
  func reveal(_ rect: CGRect)
  func choose(_ language: String)
  func remove(keepText: Bool)
}

struct ReadOnlyCode: UIViewRepresentable {
  @Environment(\.font) private var font
  @Environment(\.fontResolutionContext) private var fontContext
  let language: String?
  let text: String

  let originalCode: String?

  init(language: String?, text: String, originalCode: String? = nil) {
    self.originalCode = originalCode
    self.language = language
    self.text = text
  }

  func makeUIView(context: Context) -> CodeBlockView { CodeBlockView(nil) }
  func updateUIView(_ view: CodeBlockView, context: Context) {
    view.setPointSize(CTFontGetSize((font ?? .body).resolve(in: fontContext).ctFont))
    view.display(
      Self.content(text),
      language: language ?? "",
      originalCode: originalCode.map(Self.content)
    )
  }

  private static func content(_ text: String) -> String {
    text.hasSuffix("\n") ? String(text.dropLast()) : text
  }
  func sizeThatFits(_ proposal: ProposedViewSize, uiView: CodeBlockView, context: Context)
    -> CGSize?
  {
    guard let width = proposal.width, width > 0, width.isFinite else { return nil }
    return CGSize(width: width, height: uiView.height(for: width))
  }
}

@MainActor package final class CodeBlockView: UIView, UITextViewDelegate {
  private weak var block: (any CodeBlockEditing)?
  private var readLanguage: String?
  private var copySymbol: UIImageView?
  private var copyFeedback: Task<Void, Never>?
  private var originalCode: String?
  private let horizontalScroll: UIScrollView?
  private var unwrappedWidth: CGFloat = 0
  private final class Input: UITextView {
    private let localHistory = UndoManager()
    override var undoManager: UndoManager? { localHistory }
  }
  package let field: UITextView = Input()
  package let dragArea = UIView()
  private let lang = UIButton(type: .system)
  private let more = UIButton(type: .system)
  private var highlighting: Task<Void, Never>?
  @Dependency(SyntaxHighlightingService.self) private var highlighter
  private var original = ""
  private var font = UIFont.monospacedSystemFont(
    ofSize: UIFont.preferredFont(forTextStyle: .body).pointSize, weight: .regular)

  package init(_ block: (any CodeBlockEditing)?) {
    self.block = block
    horizontalScroll = block == nil ? UIScrollView() : nil
    super.init(frame: .zero)
    backgroundColor = .tertiarySystemFill
    layer.cornerRadius = Constants.cornerRadius
    layer.cornerCurve = .continuous
    configureInput()
    configureHeader()
  }

  private func configureInput() {
    field.backgroundColor = .clear
    field.text = block?.code ?? ""
    field.isEditable = block != nil
    field.isSelectable = true
    field.isScrollEnabled = false
    field.font = font
    field.adjustsFontForContentSizeCategory = block != nil
    field.textContainerInset = .zero
    field.textContainer.lineFragmentPadding = 0
    field.autocorrectionType = .no
    field.autocapitalizationType = .none
    field.smartQuotesType = .no
    field.smartDashesType = .no
    field.smartInsertDeleteType = .no
    field.spellCheckingType = .no
    field.keyboardType = .default
    field.accessibilityIdentifier = "community.codeField"
    field.accessibilityLabel = String(localized: .codeLabel)
    field.delegate = self
    if let horizontalScroll {
      horizontalScroll.accessibilityIdentifier = "community.codeScroll"
      horizontalScroll.showsVerticalScrollIndicator = false
      horizontalScroll.contentInsetAdjustmentBehavior = .never
      horizontalScroll.addSubview(field)
      addSubview(horizontalScroll)
    } else {
      addSubview(field)
    }
  }

  package required init?(coder: NSCoder) { nil }

  private func configureHeader() {
    if block != nil {
      dragArea.accessibilityLabel = String(localized: .codeMove)
      dragArea.accessibilityIdentifier = "codeDragArea"
      addSubview(dragArea)
    }
    for button in [lang, more] {
      button.tintColor = .secondaryLabel
      button.showsMenuAsPrimaryAction = block != nil
      addSubview(button)
    }
    lang.contentHorizontalAlignment = .leading
    lang.titleLabel?.font = .preferredFont(forTextStyle: .subheadline)
    lang.accessibilityIdentifier = "languageMenu"
    guard block != nil else {
      configureCopyButton()
      return
    }
    more.accessibilityIdentifier = "blockMenu"
    more.setImage(UIImage(systemName: Constants.options), for: .normal)
    configureMenus()
    highlight()
  }

  package func height(for width: CGFloat) -> CGFloat {
    let bodyWidth = max(1, width - 2 * Constants.inset, unwrappedWidth)
    let size = field.sizeThatFits(CGSize(width: bodyWidth, height: .greatestFiniteMagnitude))
    return Constants.headerHeight + Constants.inset + ceil(max(2 * font.lineHeight, size.height))
  }

  package override func layoutSubviews() {
    super.layoutSubviews()
    let inset = Constants.inset
    let header = Constants.headerHeight
    let actionX = bounds.width - header - Constants.menuInset
    let maxWidth = max(1, actionX - inset * 2 - (field.isEditable ? Constants.dragWidth : 0))
    let labelWidth = min(maxWidth, ceil(lang.intrinsicContentSize.width) + Constants.iconSpacing)
    lang.frame = CGRect(x: inset, y: 0, width: labelWidth, height: header)
    dragArea.frame = CGRect(
      x: lang.frame.maxX, y: 0, width: max(0, actionX - lang.frame.maxX), height: header)
    more.frame = CGRect(x: actionX, y: 0, width: header, height: header)
    let body = CGRect(
      x: inset, y: header, width: max(1, bounds.width - inset * 2),
      height: max(1, bounds.height - header - inset))
    if let horizontalScroll {
      horizontalScroll.frame = body
      let size = CGSize(width: max(unwrappedWidth, body.width), height: body.height)
      field.frame = CGRect(origin: .zero, size: size)
      horizontalScroll.contentSize = size
    } else {
      field.frame = body
    }
  }

  package override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil && block?.focusOnLoad == true {
      Task { @MainActor [weak self] in self?.focus() }
    }
  }

  package func focus() {
    guard window != nil, let block, block.focusOnLoad else { return }
    block.focusOnLoad = false
    field.becomeFirstResponder()
    field.selectedRange = NSRange(location: field.text.utf16.count, length: 0)
  }

  package func textViewDidBeginEditing(_ textView: UITextView) {
    original = textView.text
    block?.began()
    reveal()
  }

  package func textViewDidEndEditing(_ textView: UITextView) {
    block?.ended(original: original)
    field.undoManager?.removeAllActions()
  }

  package func textViewDidChangeSelection(_ textView: UITextView) {
    if textView.isFirstResponder { reveal() }
  }

  package func textViewDidChange(_ textView: UITextView) {
    guard let block else { return }
    block.code = textView.text
    block.changed()
    highlight()
    reveal()
  }

  private func reveal() {
    Task { @MainActor [weak self] in
      guard let self, field.isFirstResponder, let range = field.selectedTextRange else { return }
      block?.reveal(field.caretRect(for: range.end))
    }
  }

  package func pair(_ left: String, _ right: String) {
    let range = field.selectedRange
    let body = (field.text as NSString).substring(with: range)
    field.insertText(left + body + right)
    field.selectedRange = NSRange(
      location: range.location + left.utf16.count + body.utf16.count, length: 0)
  }

  func setPointSize(_ size: CGFloat) {
    guard font.pointSize != size else { return }
    font = .monospacedSystemFont(ofSize: size, weight: .regular)
    field.font = font
    measureCode()
    highlight()
  }

  func display(_ text: String, language: String, originalCode: String? = nil) {
    guard field.text != text || readLanguage != language || self.originalCode != originalCode else {
      return
    }
    self.originalCode = originalCode
    copyFeedback?.cancel()
    copyFeedback = nil
    copySymbol?.image = UIImage(systemName: Constants.copyIcon)
    readLanguage = language
    field.text = text
    measureCode()
    horizontalScroll?.contentOffset = .zero
    lang.setTitle(language.isEmpty ? String(localized: .codePlain) : language, for: .normal)
    highlight()
    setNeedsLayout()
  }

  private func measureCode() {
    let measured = (field.text as NSString).boundingRect(
      with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
      options: [.usesLineFragmentOrigin, .usesFontLeading],
      attributes: [.font: font],
      context: nil
    )
    unwrappedWidth = ceil(measured.width) + 1
    setNeedsLayout()
  }

  func copyCode(to pasteboard: UIPasteboard) {
    pasteboard.string = originalCode ?? field.text
  }

  @objc private func copyBlock() {
    copyCode(to: .general)
    if copyFeedback == nil {
      transitionCopySymbol(to: Constants.copiedIcon)
    }
    copyFeedback?.cancel()
    copyFeedback = Task { @MainActor [weak self] in
      try? await Task.sleep(for: Constants.copyFeedbackDuration)
      guard !Task.isCancelled, let self else { return }
      transitionCopySymbol(to: Constants.copyIcon)
      copyFeedback = nil
    }
  }

  package func configureMenus() {
    guard let block else { return }
    configureLanguageTitle(block.language)
    configureActions(block)
  }

  private func configureLanguageTitle(_ language: String) {
    let title = language.isEmpty ? String(localized: .codePlain) : language
    var style = UIButton.Configuration.plain()
    style.title = title
    style.titleLineBreakMode = .byTruncatingTail
    style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
      var value = incoming
      value.font = .preferredFont(forTextStyle: .subheadline)
      return value
    }
    style.image = UIImage(systemName: Constants.chevron)
    style.preferredSymbolConfigurationForImage = .init(pointSize: 11, weight: .semibold)
    style.imagePlacement = .trailing
    style.imagePadding = Constants.iconSpacing
    style.contentInsets = .zero
    style.baseForegroundColor = .secondaryLabel
    lang.configuration = style
    setNeedsLayout()
  }

  private func configureActions(_ block: any CodeBlockEditing) {
    lang.menu = UIMenu(
      children: Constants.languages.map { value in
        UIAction(
          title: value.isEmpty ? String(localized: .codePlain) : value,
          state: block.language == value ? .on : .off
        ) { [weak self] _ in
          guard let self, let block = self.block else { return }
          block.choose(value)
        }
      })
    more.menu = UIMenu(children: [
      UIAction(title: String(localized: .codeCopy), image: UIImage(systemName: Constants.copy)) {
        [weak block] _ in UIPasteboard.general.string = block?.code
      },
      UIAction(title: String(localized: .codeConvert), image: UIImage(systemName: Constants.format))
      { [weak block] _ in
        if let block { block.remove(keepText: true) }
      },
      UIAction(
        title: String(localized: .codeRemove), image: UIImage(systemName: Constants.trash),
        attributes: .destructive
      ) { [weak block] _ in
        if let block { block.remove(keepText: false) }
      },
    ])
  }

  package func highlight() {
    highlighting?.cancel()
    let code = field.text ?? ""
    let language = block?.language ?? readLanguage ?? ""
    guard !code.isEmpty else { return }
    let service = highlighter
    highlighting = Task { @MainActor [weak self] in
      let styled =
        language.isEmpty ? nil : await service.highlight(source: code, language: language)
      guard let self, !Task.isCancelled, field.text.utf8.elementsEqual(code.utf8),
        field.markedTextRange == nil
      else { return }
      let storage = field.textStorage
      storage.beginEditing()
      storage.setAttributes(
        [.font: font, .foregroundColor: UIColor.label],
        range: NSRange(location: 0, length: storage.length))
      if let styled, String(styled.characters).utf8.elementsEqual(code.utf8) {
        var offset = 0
        for run in styled.runs {
          let count = String(styled[run.range].characters).utf16.count
          if let color = run.foregroundColor {
            storage.addAttribute(
              .foregroundColor, value: UIColor(color),
              range: NSRange(location: offset, length: count))
          }
          offset += count
        }
      }
      storage.endEditing()
      if field.isEditable && field.selectedRange.length == 0 {
        field.typingAttributes = [.font: font, .foregroundColor: UIColor.label]
      }
    }
  }
}

private extension CodeBlockView {
  private func transitionCopySymbol(to name: String) {
    guard let image = UIImage(systemName: name) else { return }
    if UIAccessibility.isReduceMotionEnabled {
      copySymbol?.image = image
    } else {
      copySymbol?.setSymbolImage(image, contentTransition: .replace.magic(fallback: .replace))
    }
  }

  private func configureCopyButton() {
    lang.isUserInteractionEnabled = false
    lang.accessibilityTraits = .staticText
    let icon = UIImageView()
    icon.preferredSymbolConfiguration = Constants.copySymbolConfiguration
    icon.contentMode = .center
    icon.frame = more.bounds
    icon.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    more.addSubview(icon)
    copySymbol = icon
    more.accessibilityLabel = String(localized: .codeCopy)
    more.accessibilityIdentifier = "copyCode"
    more.addTarget(self, action: #selector(copyBlock), for: .touchUpInside)
  }
}

private enum Constants {
  static let trash = "trash"
  static let format = "textformat"
  static let options = "ellipsis"
  static let chevron = "chevron.down"
  static let copyIcon = "square.on.square"
  static let copiedIcon = "checkmark"
  static let copySymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 13, weight: .regular)
  static let copyFeedbackDuration: Duration = .seconds(1)
  static let copy = "doc.on.doc"
  static let inset: CGFloat = 14
  static let headerHeight: CGFloat = 44
  static let menuInset: CGFloat = 4
  static let dragWidth: CGFloat = 48
  static let cornerRadius: CGFloat = 14
  static let iconSpacing: CGFloat = 6
  static let languages = [
    "", "swift", "python", "javascript", "typescript", "kotlin", "java", "go", "rust", "json",
    "sql", "bash", "html", "css", "cpp", "ruby",
  ]
}
