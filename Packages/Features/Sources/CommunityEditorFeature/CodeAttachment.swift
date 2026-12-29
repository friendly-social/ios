import CommunityMarkdownFeature
import Synchronization
import UIKit

@MainActor final class CodeAttachment: BlockAttachment, EditorBlockContent {
  private nonisolated let payload = Mutex((code: "", language: ""))
  nonisolated var code: String {
    get { payload.withLock { $0.code } }
    set { payload.withLock { $0.code = newValue } }
  }
  nonisolated var language: String {
    get { payload.withLock { $0.language } }
    set { payload.withLock { $0.language = newValue } }
  }
  var focusOnLoad = false
  private var originalLanguage = ""
  lazy var box: CodeBlockView = {
    let box = CodeBlockView(self)
    enableDrag(on: box.dragArea)
    box.field.textDropDelegate = self
    return box
  }()

  init(code: String, language: String = "") {
    super.init(data: nil, ofType: nil)
    self.code = code
    self.language = language
    allowsTextAttachmentView = true
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    code = coder.decodeObject(of: NSString.self, forKey: "body") as String? ?? ""
    language = coder.decodeObject(of: NSString.self, forKey: "language") as String? ?? ""
    allowsTextAttachmentView = true
  }

  override func encode(with coder: NSCoder) {
    super.encode(with: coder)
    coder.encode(code, forKey: "body")
    coder.encode(language, forKey: "language")
  }

  var markdown: String {
    let fence = EditorMarkdownBlock.fence(for: code)
    return fence + language + "\n" + code + "\n" + fence
  }

  var blockView: UIView { box }

  func height(for width: CGFloat) -> CGFloat { box.height(for: width) }
}

extension CodeAttachment: CodeBlockEditing {
  func began() {
    originalLanguage = language
    model?.activeBlock = self
  }
  func ended(original: String) {
    guard let model else { return }
    if model.activeBlock === self { model.activeBlock = nil }
    if original != code || originalLanguage != language {
      model.recordCode(self, previous: original, language: originalLanguage)
    }
  }
  func changed() { model?.codeChanged(self) }
  func reveal(_ rect: CGRect) { model?.revealCode(box.field, rect: rect) }
  func choose(_ language: String) { model?.changeLanguage(self, to: language) }
  func remove(keepText: Bool) { model?.removeBlock(self, keepText: keepText) }
}

extension CodeAttachment: UITextDropDelegate {
  func textDroppableView(
    _ textDroppableView: UIView & UITextDroppable,
    proposalForDrop drop: any UITextDropRequest
  ) -> UITextDropProposal {
    if drop.dropSession.items.contains(where: { $0.localObject is EditorBlockAttachment }) {
      return UITextDropProposal(operation: .cancel)
    }
    return drop.suggestedProposal
  }
}
