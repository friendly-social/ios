import UIKit

@MainActor struct EditorHistory {
  private let fallback = UndoManager()

  func manager(for view: PhotoTextArea?, block: CodeAttachment?) -> UndoManager {
    block?.box.field.undoManager ?? view?.systemUndoManager ?? fallback
  }

  func perform(in manager: UndoManager, change: () -> Void) {
    manager.beginUndoGrouping()
    defer { manager.endUndoGrouping() }
    change()
  }

  func synchronize(in manager: UndoManager, change: () -> Void) {
    manager.disableUndoRegistration()
    defer { manager.enableUndoRegistration() }
    change()
  }
}
