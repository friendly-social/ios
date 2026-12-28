import SwiftUI

public struct PhotoViewer: View {
  private let pageID: UUID?
  private let image: UIImage
  private let imageLabel: Text
  private let onClose: (() -> Void)?
  private let sourceFrame: CGRect
  private let animateOpening: Bool
  private let sourceCornerRadius: CGFloat

  public init(
    image: UIImage,
    imageLabel: Text,
    sourceFrame: CGRect,
    animateOpening: Bool = true,
    sourceCornerRadius: CGFloat = 0,
    pageID: UUID? = nil,
    onClose: (() -> Void)? = nil
  ) {
    self.pageID = pageID
    self.onClose = onClose
    self.image = image
    self.imageLabel = imageLabel
    self.sourceFrame = sourceFrame
    self.animateOpening = animateOpening
    self.sourceCornerRadius = sourceCornerRadius
  }
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var viewModel = PhotoViewerModel()
  @State private var viewport = CGRect.zero
  @State private var isInteractive = false
  @State private var isExpanded = false
  @State private var isClosing = false

  public var body: some View { contentView() }
}

private extension PhotoViewer {
  private var settleAnimation: Animation? {
    reduceMotion ? nil : .spring(response: Constants.springResponse, dampingFraction: Constants.springDamping)
  }

  private var presentationAnimation: Animation? {
    guard !reduceMotion else { return nil }
    if sourceCornerRadius > Constants.zero {
      return .easeInOut(duration: Constants.avatarTransitionDuration)
    }
    return settleAnimation
  }

  private func contentView() -> some View {
    Color.clear
      .overlay { photoView() }
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { viewport = $0 }
      .ignoresSafeArea()
      .background {
        if pageID == nil { Constants.background.opacity(backgroundOpacity).ignoresSafeArea() }
      }
      .overlay(alignment: .topLeading) {
        if pageID == nil { closeButton() }
      }
      .preference(key: PhotoControlsKey.self, value: controls)
      .statusBarHidden()
      .preferredColorScheme(.dark)
      .presentationBackground(.clear)
      .interactiveDismissDisabled()
      .sensoryFeedback(.impact(weight: .light), trigger: viewModel.feedbackTrigger)
      .task(id: viewport.isEmpty) { if !viewport.isEmpty { await openPhoto() } }
      .transaction { $0.disablesAnimations = false }
  }

  @ViewBuilder
  private func photoView() -> some View {
    if !viewport.isEmpty {
      let size = fittedSize(in: viewport.size)
      ZStack {
        // Keep the transition image laid out at the drag position before dismissal starts.
        transitionImage(size: size)
          .animation(nil) { image in
            image.opacity(isInteractive ? Constants.hidden : Constants.visible)
          }
        if isInteractive {
          PhotoScrollView(
            image: image,
            size: size,
            model: viewModel,
            isPaged: pageID != nil,
            reduceMotion: reduceMotion,
            dismissPhoto: closePhoto
          )
          .scaleEffect(viewModel.displayScale)
          .offset(viewModel.dismissalOffset)
          .transition(.identity)
        }
      }
      .frame(width: viewport.width, height: viewport.height)
      .clipped()
      .contentShape(.rect)
      .allowsHitTesting(!isClosing)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(imageLabel)
      .accessibilityAddTraits(.isImage)
      .accessibilityAction(named: .photoViewerToggleZoom) { viewModel.requestZoom() }
      .accessibilityAction(.escape) { closePhoto() }
    }
  }

  private func transitionImage(size: CGSize) -> some View {
    let source = sourceFrame.isEmpty ? viewport : sourceFrame
    let x =
      isExpanded
      ? viewport.width / 2 + viewModel.dismissalOffset.width : source.midX - viewport.minX
    let y =
      isExpanded
      ? viewport.height / 2 + viewModel.dismissalOffset.height : source.midY - viewport.minY
    return PhotoTransitionImage(
      image: Image(uiImage: image),
      size: isExpanded ? size : source.size,
      cornerRadius: isExpanded ? Constants.zero : sourceCornerRadius,
      fillsSource: sourceCornerRadius > Constants.zero)
      .scaleEffect(isExpanded ? viewModel.displayScale : Constants.unitScale)
      .position(x: x, y: y)
      .opacity(!isExpanded && sourceFrame.isEmpty ? Constants.hidden : Constants.visible)
  }

  private var backgroundOpacity: Double {
    isExpanded ? viewModel.backgroundOpacity : Constants.hidden
  }

  private var controls: PhotoControlsKey.Value {
    guard let pageID else { return [:] }
    let controls = PhotoControls(
      backgroundOpacity: backgroundOpacity,
      visible: viewModel.showsControls && isExpanded && !isClosing,
      close: closePhoto
    )
    return [pageID: controls]
  }

  private func closeButton() -> some View {
    PhotoCloseButton(action: closePhoto)
      .opacity(viewModel.showsControls && isExpanded ? Constants.visible : Constants.hidden)
      .allowsHitTesting(viewModel.showsControls && !isClosing)
      .accessibilityHidden(!viewModel.showsControls)
  }

  private func fittedSize(in viewport: CGSize) -> CGSize {
    let size = image.size
    guard size.width > Constants.zero, size.height > Constants.zero else { return viewport }
    let factor = min(viewport.width / size.width, viewport.height / size.height)
    return CGSize(width: size.width * factor, height: size.height * factor)
  }

  private func openPhoto() async {
    guard !isExpanded else { return }
    if !animateOpening || sourceFrame.isEmpty {
      isExpanded = true
      isInteractive = true
      return
    }
    // Commit the source frame before starting the only transition in this presentation.
    try? await Task.sleep(for: Constants.presentationDelay)
    guard !Task.isCancelled, !isClosing else { return }
    withAnimation(presentationAnimation) {
      isExpanded = true
    } completion: {
      if !isClosing { isInteractive = true }
    }
  }

  private func closePhoto() {
    guard !isClosing else { return }
    isClosing = true
    isInteractive = false
    withAnimation(presentationAnimation, completionCriteria: .removed) {
      isExpanded = false
    } completion: {
      var transaction = Transaction(animation: nil)
      transaction.disablesAnimations = true
      withTransaction(transaction) {
        if let onClose { onClose() } else { dismiss() }
      }
    }
  }
}

package extension View {
  func galleryChrome(currentID: UUID, fallback: @escaping () -> Void) -> some View {
    backgroundPreferenceValue(PhotoControlsKey.self) { pages in
      Constants.background
        .opacity(pages[currentID]?.backgroundOpacity ?? Constants.visible)
        .ignoresSafeArea()
    }
    .overlayPreferenceValue(PhotoControlsKey.self, alignment: .topLeading) { pages in
      let controls = pages[currentID]
      let visible = controls?.visible ?? true
      PhotoCloseButton(action: controls?.close ?? fallback)
        .opacity(visible ? Constants.visible : Constants.hidden)
        .allowsHitTesting(visible)
        .accessibilityHidden(!visible)
    }
  }
}

private struct PhotoControls {
  let backgroundOpacity: Double
  let visible: Bool
  let close: () -> Void
}

private enum PhotoControlsKey: PreferenceKey {
  static var defaultValue: [UUID: PhotoControls] { [:] }

  static func reduce(value: inout [UUID: PhotoControls], nextValue: () -> [UUID: PhotoControls]) {
    value.merge(nextValue()) { _, latest in latest }
  }
}

private struct PhotoCloseButton: View {
  private let action: () -> Void

  init(action: @escaping () -> Void) { self.action = action }

  var body: some View {
    Button(.photoViewerClose, systemImage: Constants.close, action: action)
      .labelStyle(.iconOnly)
      .frame(width: Constants.touchTarget, height: Constants.touchTarget)
      .buttonStyle(.glass)
      .buttonBorderShape(.circle)
      .controlSize(.large)
      .padding(Constants.padding)
  }
}

private enum Constants {
  static let presentationDelay = Duration.milliseconds(20)
  static let unitScale: CGFloat = 1
  static let zero: CGFloat = 0
  static let touchTarget: CGFloat = 44
  static let padding: CGFloat = 16
  static let springResponse: Double = 0.32
  static let springDamping: Double = 0.82
  static let avatarTransitionDuration: Double = 0.28
  static let visible: Double = 1
  static let hidden: Double = 0
  static let background = Color.black
  static let close = "xmark"
}
