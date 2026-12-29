import SwiftUI
import UIKit

extension View {
  public func linkEditor(
    _ model: LinkEditorViewModel?,
    onDismiss: @escaping () -> Void
  ) -> some View {
    modifier(LinkEditorModifier(model: model, onDismiss: onDismiss))
  }
}

private struct LinkEditorModifier: ViewModifier {
  @Environment(\.openURL) private var openURL
  private let model: LinkEditorViewModel?
  private let onDismiss: () -> Void

  init(model: LinkEditorViewModel?, onDismiss: @escaping () -> Void) {
    self.model = model
    self.onDismiss = onDismiss
  }

  func body(content: Content) -> some View {
    content.background {
      LinkEditorAlertView(
        model: model,
        message: model?.contextMessage ?? model.map { String(localized: $0.message) },
        onDismiss: onDismiss,
        openURL: { openURL($0) }
      )
    }
  }
}

private struct LinkEditorAlertView: UIViewControllerRepresentable {
  private let model: LinkEditorViewModel?
  private let message: String?
  private let onDismiss: () -> Void
  private let openURL: (URL) -> Void

  init(
    model: LinkEditorViewModel?,
    message: String?,
    onDismiss: @escaping () -> Void,
    openURL: @escaping (URL) -> Void
  ) {
    self.model = model
    self.message = message
    self.onDismiss = onDismiss
    self.openURL = openURL
  }

  func makeUIViewController(context: Context) -> LinkEditorAlertController {
    LinkEditorAlertController()
  }

  func updateUIViewController(_ controller: LinkEditorAlertController, context: Context) {
    controller.update(model: model, message: message, onDismiss: onDismiss, openURL: openURL)
  }
}

private final class LinkEditorAlertController: UIViewController {
  private var model: LinkEditorViewModel?
  private var alert: UIAlertController?
  private var applyAction: UIAlertAction?
  private var message: String?
  private var onDismiss: () -> Void = {}
  private var openURL: (URL) -> Void = { _ in }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    presentIfNeeded()
  }
}

private extension LinkEditorAlertController {
  func update(
    model: LinkEditorViewModel?,
    message: String?,
    onDismiss: @escaping () -> Void,
    openURL: @escaping (URL) -> Void
  ) {
    self.model = model
    self.message = message
    self.onDismiss = onDismiss
    self.openURL = openURL
    if model == nil {
      alert?.dismiss(animated: true)
      alert = nil
      applyAction = nil
    } else {
      refreshValidation()
      presentIfNeeded()
    }
  }

  private func presentIfNeeded() {
    guard let model, alert == nil, viewIfLoaded?.window != nil else { return }
    let alert = UIAlertController(
      title: String(localized: .linkEditorTitle),
      message: message,
      preferredStyle: .alert
    )
    alert.addTextField { [weak self] field in self?.configure(field, model: model) }
    addActions(to: alert, model: model)
    self.alert = alert
    present(alert, animated: true)
  }

  private func configure(_ field: UITextField, model: LinkEditorViewModel) {
    field.text = model.address
    field.placeholder = String(localized: .linkEditorPlaceholder)
    field.keyboardType = .URL
    field.textContentType = .URL
    field.autocapitalizationType = .none
    field.autocorrectionType = .no
    field.addTarget(self, action: #selector(addressChanged), for: .editingChanged)
  }

  private func addActions(to alert: UIAlertController, model: LinkEditorViewModel) {
    let apply = action(.linkEditorApply) { model.apply() }
    apply.isEnabled = model.canApply
    applyAction = apply
    alert.addAction(apply)
    if let url = model.originalURL {
      alert.addAction(action(.linkEditorOpen) { [weak self] in self?.openURL(url) })
    }
    if model.canRemove {
      alert.addAction(action(.linkEditorRemove, style: .destructive) { model.remove() })
    }
    alert.addAction(action(.linkEditorCancel, style: .cancel) {})
  }

  private func action(
    _ title: LocalizedStringResource,
    style: UIAlertAction.Style = .default,
    perform: @escaping () -> Void
  ) -> UIAlertAction {
    UIAlertAction(title: String(localized: title), style: style) { [weak self] _ in
      perform()
      self?.onDismiss()
    }
  }

  @objc private func addressChanged(_ field: UITextField) {
    model?.updateAddress(field.text ?? "")
    if let model, field.text != model.address { field.text = model.address }
    refreshValidation()
  }

  private func refreshValidation() {
    guard let model else { return }
    let message = model.contextMessage ?? String(localized: model.message)
    if alert?.message != message { alert?.message = message }
    if applyAction?.isEnabled != model.canApply { applyAction?.isEnabled = model.canApply }
  }
}
