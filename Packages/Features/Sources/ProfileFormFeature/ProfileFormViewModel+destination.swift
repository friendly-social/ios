import LinkEditorFeature

extension ProfileFormViewModel {
  enum Destination: Identifiable {
    case aboutEditor
    case avatarPicker
    case website(LinkEditorViewModel)

    var id: ID {
      switch self {
      case .aboutEditor: .aboutEditor
      case .avatarPicker: .avatarPicker
      case .website: .website
      }
    }

    enum ID { case aboutEditor, avatarPicker, website }
  }
}
