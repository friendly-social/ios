import SwiftUI
import Translation

struct CommunityPostTranslationView<Content: View>: View {
  let original: CommunityFeedPost.Content
  let allowsTranslation: Bool
  @ViewBuilder let content: (CommunityFeedPost.Content, CommunityPostTranslationViewModel?) -> Content
  @State private var model = CommunityPostTranslationViewModel()

  var body: some View { contentView() }
}

private extension CommunityPostTranslationView {
  @ViewBuilder
  private func contentView() -> some View {
    if allowsTranslation { translatedContentView() }
    else { content(original, nil) }
  }

  private func translatedContentView() -> some View {
    let requestID = model.requestID
    let attemptID = model.attemptID
    return content(displayedContent, model)
      .task(id: ObjectIdentifier(original)) { await model.load(original) }
      .task(id: requestID) {
        if let requestID { await model.translateRequested(requestID) }
      }
      .task(id: attemptID) {
        if let attemptID { await model.waitForTranslation(attemptID) }
      }
      .modifier(LanguagePreparation(model: model))
      .onDisappear { model.stop() }
  }

  private var displayedContent: CommunityFeedPost.Content {
    guard let content = model.content, content.source == original.source else { return original }
    return content
  }
}

private struct LanguagePreparation: ViewModifier {
  let model: CommunityPostTranslationViewModel

  @ViewBuilder
  func body(content: Content) -> some View {
    if #available(iOS 26.4, *) {
      let id = model.downloadID
      let target = model.targetLanguage
      let configuration = id.map { _ in
        TranslationSession.Configuration(
          source: Locale.Language(identifier: target.next.rawValue),
          target: Locale.Language(identifier: target.rawValue),
          preferredStrategy: .lowLatency
        )
      }
      content.translationTask(configuration) { @Sendable session in
        guard let id, await model.downloadID == id else { return }
        do {
          try await session.prepareTranslation()
          try Task.checkCancellation()
          await model.languagesPrepared(id)
        } catch {
          await model.downloadCancelled(id)
        }
      }
    } else {
      content
    }
  }
}
