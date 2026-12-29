import Foundation
import Observation

@MainActor @Observable
final class PhotoViewerModel {
  private(set) var dismissalOffset = CGSize.zero
  private(set) var feedbackTrigger = 0
  private(set) var zoomRequest = 0
  private(set) var showsControls = true
  private(set) var zoomActive = false
  private var didSignalDismissal = false

  var displayScale: CGFloat { 1 - dismissalProgress * Constants.dismissShrink }
  var backgroundOpacity: Double { Double(1 - dismissalProgress * Constants.backgroundFade) }

  func zoomChanged(active: Bool) {
    zoomActive = active
    if active { cancelDrag() }
  }

  func canBeginDismissal(velocity: CGPoint) -> Bool {
    !zoomActive && abs(velocity.y) > abs(velocity.x)
  }

  func signalZoom() { feedbackTrigger += 1 }

  func requestZoom() {
    zoomRequest += 1
    signalZoom()
  }

  func dragChanged(translation: CGSize) {
    guard !zoomActive else { return }
    dismissalOffset = translation
    if dismissalProgress >= 1 && !didSignalDismissal {
      feedbackTrigger += 1
      didSignalDismissal = true
    }
  }

  func dragEnded(translation: CGSize, predictedTranslation: CGSize) -> Bool {
    defer { didSignalDismissal = false }
    let distance = abs(translation.height)
    let flick =
      distance >= Constants.flickDistance
      && abs(predictedTranslation.height) >= Constants.dismissDistance
    guard !zoomActive, distance >= Constants.dismissDistance || flick else {
      dismissalOffset = .zero
      return false
    }
    if !didSignalDismissal { feedbackTrigger += 1 }
    return true
  }

  func cancelDrag() {
    dismissalOffset = .zero
    didSignalDismissal = false
  }

  func singleTapped() { showsControls.toggle() }
}

private extension PhotoViewerModel {
  private var dismissalProgress: CGFloat {
    min(1, abs(dismissalOffset.height) / Constants.dismissDistance)
  }
}

private enum Constants {
  static let dismissDistance: CGFloat = 140
  static let flickDistance: CGFloat = 35
  static let dismissShrink: CGFloat = 0.2
  static let backgroundFade: CGFloat = 0.8
}
