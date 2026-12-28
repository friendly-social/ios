import SwiftUI
import UIKit

struct PhotoScrollView: UIViewRepresentable {
  let image: UIImage
  let size: CGSize
  let model: PhotoViewerModel
  let isPaged: Bool
  let reduceMotion: Bool
  let dismissPhoto: () -> Void

  func makeUIView(context: Context) -> PhotoScrollArea {
    let content = UIImageView(image: image)
    content.contentMode = .scaleAspectFit
    return PhotoScrollArea(content: content, model: model, isPaged: isPaged)
  }

  func updateUIView(_ view: PhotoScrollArea, context: Context) {
    view.dismissPhoto = dismissPhoto
    view.configure(imageSize: size)
    if view.zoomRequest != model.zoomRequest {
      view.toggleZoom(at: view.centerPoint, animated: !reduceMotion)
    }
  }
}

final class PhotoScrollArea: UIScrollView, UIScrollViewDelegate {
  private let content: UIView
  private let model: PhotoViewerModel
  private let isPaged: Bool
  var dismissPhoto: (() -> Void)?
  private lazy var dismissal = UIPanGestureRecognizer(target: self, action: #selector(dragged))
  private var imageSize = CGSize.zero
  private var viewport = CGSize.zero
  private(set) var zoomRequest: Int

  init(content: UIView, model: PhotoViewerModel, isPaged: Bool) {
    self.isPaged = isPaged
    self.content = content
    self.model = model
    zoomRequest = model.zoomRequest
    super.init(frame: .zero)
    content.isUserInteractionEnabled = false
    addSubview(content)
    delegate = self
    contentInsetAdjustmentBehavior = .never
    showsHorizontalScrollIndicator = false
    showsVerticalScrollIndicator = false
    maximumZoomScale = Constants.maximumZoom
    bounces = true
    bouncesZoom = true
    alwaysBounceHorizontal = !isPaged
    dismissal.maximumNumberOfTouches = 1
    addGestureRecognizer(dismissal)
    configureTaps()
  }

  required init?(coder: NSCoder) { nil }

  var centerPoint: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

  func configure(imageSize: CGSize) {
    guard self.imageSize != imageSize else { return }
    self.imageSize = imageSize
    setNeedsLayout()
  }

  override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
    if gestureRecognizer === panGestureRecognizer {
      if zoomScale > minimumZoomScale { return true }
      // The gallery handles both page turns and overscroll at its edges.
      let velocity = panGestureRecognizer.velocity(in: self)
      return !isPaged && abs(velocity.x) > abs(velocity.y)
    }
    guard gestureRecognizer === dismissal else {
      return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
    return !isZooming && model.canBeginDismissal(velocity: dismissal.velocity(in: self))
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.size != .zero, imageSize != .zero else { return }
    if viewport != bounds.size || content.bounds.size != imageSize {
      viewport = bounds.size
      setZoomScale(minimumZoomScale, animated: false)
      content.frame = CGRect(origin: .zero, size: imageSize)
      contentSize = imageSize
    }
    centerImage()
  }

  func viewForZooming(in scrollView: UIScrollView) -> UIView? { content }

  func scrollViewDidZoom(_ scrollView: UIScrollView) {
    centerImage()
    let enlarged = zoomScale > minimumZoomScale
    alwaysBounceVertical = enlarged
    alwaysBounceHorizontal = !isPaged || enlarged
    model.zoomChanged(active: enlarged || isZooming)
  }

  func scrollViewDidEndZooming(
    _ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat
  ) {
    model.zoomChanged(active: scale > minimumZoomScale)
  }

  func toggleZoom(at point: CGPoint, animated: Bool) {
    zoomRequest = model.zoomRequest
    guard animated else {
      applyZoom(at: point)
      return
    }
    UIView.animate(
      withDuration: Constants.zoomDuration,
      delay: 0,
      options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]
    ) {
      self.applyZoom(at: point)
    }
  }
}

private extension PhotoScrollArea {
  private func applyZoom(at point: CGPoint) {
    if zoomScale > minimumZoomScale {
      setZoomScale(minimumZoomScale, animated: false)
    } else {
      let focus = content.convert(point, from: self)
      let width = bounds.width / Constants.doubleTapZoom
      let height = bounds.height / Constants.doubleTapZoom
      let origin = CGPoint(x: focus.x - width / 2, y: focus.y - height / 2)
      zoom(to: CGRect(origin: origin, size: CGSize(width: width, height: height)), animated: false)
    }
    layoutIfNeeded()
  }

  @objc private func dragged() {
    let point = dismissal.translation(in: window)
    let translation = CGSize(width: point.x, height: point.y)
    switch dismissal.state {
    case .began, .changed:
      model.dragChanged(translation: translation)
    case .ended:
      let velocity = dismissal.velocity(in: window)
      let projected = CGSize(
        width: point.x, height: point.y + velocity.y * Constants.projectionTime)
      let shouldClose = withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .spring()) {
        model.dragEnded(translation: translation, predictedTranslation: projected)
      }
      if shouldClose { dismissPhoto?() }
    case .cancelled, .failed:
      withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .spring()) { model.cancelDrag() }
    default: break
    }
  }

  private func centerImage() {
    content.center = CGPoint(
      x: max(bounds.width, contentSize.width) / 2,
      y: max(bounds.height, contentSize.height) / 2
    )
  }

  private func configureTaps() {
    let single = UITapGestureRecognizer(target: self, action: #selector(singleTapped))
    let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
    double.numberOfTapsRequired = Constants.doubleTapCount
    single.require(toFail: double)
    addGestureRecognizer(single)
    addGestureRecognizer(double)
  }

  @objc private func singleTapped() {
    withAnimation(UIAccessibility.isReduceMotionEnabled ? nil : .default) { model.singleTapped() }
  }

  @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
    toggleZoom(at: gesture.location(in: self), animated: !UIAccessibility.isReduceMotionEnabled)
    model.signalZoom()
  }
}

private enum Constants {
  static let projectionTime: CGFloat = 0.2
  static let zoomDuration: TimeInterval = 0.25
  static let maximumZoom: CGFloat = 5
  static let doubleTapZoom: CGFloat = 3
  static let doubleTapCount = 2
}
