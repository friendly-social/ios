import Foundation
@testable import PhotoViewerFeature
import Testing
import UIKit

@MainActor
struct MarkdownPhotoViewerTests {
  @Test(arguments: [false, true])
  func horizontalBounceReturnsToItsOwnerAfterZoom(isPaged: Bool) {
    let model = PhotoViewerModel()
    let scroll = makeScrollView(model, isPaged: isPaged)
    #expect(scroll.bounces && scroll.bouncesZoom)
    #expect(scroll.alwaysBounceHorizontal == !isPaged)
    #expect(!scroll.alwaysBounceVertical)
    scroll.setZoomScale(3, animated: false)
    #expect(model.zoomActive)
    #expect(scroll.alwaysBounceHorizontal && scroll.alwaysBounceVertical)
    #expect(scroll.contentSize == CGSize(width: 1200, height: 900))
    scroll.setZoomScale(0.2, animated: false)
    #expect(scroll.zoomScale == 1)
    #expect(!model.zoomActive)
    #expect(scroll.alwaysBounceHorizontal == !isPaged)
    #expect(!scroll.alwaysBounceVertical)
  }

  @Test func shortDragCancelsWithoutHaptic() {
    let model = PhotoViewerModel()
    model.dragChanged(translation: CGSize(width: 5, height: 30))
    #expect(model.backgroundOpacity < 1)
    #expect(!model.dragEnded(translation: CGSize(width: 5, height: 30),
      predictedTranslation: CGSize(width: 5, height: 30)))
    #expect(model.dismissalOffset == .zero)
    #expect(model.feedbackTrigger == 0)
  }

  @Test func dismissalThresholdSignalsOnlyOncePerGesture() {
    let model = PhotoViewerModel()
    model.dragChanged(translation: CGSize(width: 0, height: 150))
    model.dragChanged(translation: CGSize(width: 0, height: 170))
    model.dragChanged(translation: CGSize(width: 0, height: 120))
    model.dragChanged(translation: CGSize(width: 0, height: 160))
    #expect(model.feedbackTrigger == 1)
    #expect(model.dragEnded(translation: CGSize(width: 0, height: 160),
      predictedTranslation: CGSize(width: 0, height: 200)))
    #expect(model.feedbackTrigger == 1)
  }

  @Test func zoomedDragPansInsteadOfDismissing() {
    let model = PhotoViewerModel()
    let scroll = makeScrollView(model)
    scroll.toggleZoom(at: scroll.centerPoint, animated: false)
    model.dragChanged(translation: CGSize(width: 900, height: 900))
    #expect(!model.dragEnded(translation: CGSize(width: 900, height: 900),
      predictedTranslation: CGSize(width: 900, height: 900)))
    #expect(model.dismissalOffset == .zero)
    #expect(model.zoomActive)
  }

  @Test func doubleTapResetsScaleAndOffset() {
    let scroll = makeScrollView(PhotoViewerModel())
    scroll.toggleZoom(at: CGPoint(x: 300, y: 400), animated: false)
    #expect(abs(scroll.zoomScale - 3) < 0.01)
    #expect(abs(scroll.contentOffset.x - 700) < 1)
    scroll.toggleZoom(at: scroll.centerPoint, animated: false)
    #expect(scroll.zoomScale == 1)
    #expect(scroll.contentOffset == .zero)
  }

  @Test func horizontalSwipeDoesNotDismissPhoto() {
    let model = PhotoViewerModel()
    #expect(!model.canBeginDismissal(velocity: CGPoint(x: 100, y: 30)))
    #expect(model.canBeginDismissal(velocity: CGPoint(x: 30, y: 100)))
  }

  @Test func fastSwipeUsesFinalTravelAfterZeroStart() {
    let model = PhotoViewerModel()
    model.dragChanged(translation: .zero)
    #expect(model.dragEnded(translation: CGSize(width: 3, height: 50),
      predictedTranslation: CGSize(width: 3, height: 210)))
    #expect(model.feedbackTrigger == 1)
  }

  @Test func verticalDragAfterZeroStartTracksTheFinger() {
    let model = PhotoViewerModel()
    model.dragChanged(translation: .zero)
    model.dragChanged(translation: CGSize(width: 2, height: 80))
    #expect(model.dismissalOffset == CGSize(width: 2, height: 80))
    model.cancelDrag()
    #expect(model.dismissalOffset == .zero)
  }
}

private extension MarkdownPhotoViewerTests {
  private func makeScrollView(_ model: PhotoViewerModel, isPaged: Bool = true) -> PhotoScrollArea {
    let view = PhotoScrollArea(content: UIView(), model: model, isPaged: isPaged)
    view.frame = CGRect(x: 0, y: 0, width: 400, height: 800)
    view.configure(imageSize: CGSize(width: 400, height: 300))
    view.layoutIfNeeded()
    return view
  }
}
