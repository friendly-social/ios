import UIKit

extension UITextView {
  func reserveSpaceBelowCaret(forSuggestions proposed: CGFloat) {
    guard proposed > 0, isFirstResponder, let selection = selectedTextRange else {
      if contentInset.bottom != 0 { contentInset.bottom = 0 }
      return
    }
    let caret = caretRect(for: selection.end)
    let bottom = adjustedContentInset.bottom - contentInset.bottom
    let usableHeight = bounds.height - adjustedContentInset.top - bottom
    let height = min(proposed, max(0, usableHeight - caret.height - textContainerInset.top))
    if contentInset.bottom != height { contentInset.bottom = height }
    let overflow = caret.maxY + height + bottom - bounds.maxY
    if overflow > 0, !isDragging, !isDecelerating {
      let offset = CGPoint(x: contentOffset.x, y: contentOffset.y + ceil(overflow))
      setContentOffset(offset, animated: false)
    }
  }
}
