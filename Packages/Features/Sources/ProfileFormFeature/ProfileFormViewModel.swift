import CommunityEditorFeature
import CommunityMarkdownService
import Dependencies
import Foundation
import LinkEditorFeature
import Models
import Observation
import PhotosUI
import ProfileFormService
import SwiftUI

@MainActor @Observable
public final class ProfileFormViewModel {
  enum ValidationError: Equatable {
    case nameRequired, nameTooLong, bioRequired, bioTooLong, websiteInvalid, websiteTooLong
  }

  enum InterestError { case tooLong, tooMany }

  private let initialProfile: ProfileInfo?
  @ObservationIgnored @Dependency(ProfileFormService.self) private var service
  private var original: Values?
  private var avatar: Avatar = .original
  private var attemptedSubmission = false
  private var destination: Destination?
  private(set) var name = ""
  private(set) var website = ""
  private(set) var interests: [String] = []
  private(set) var interest = ""
  private(set) var interestError: InterestError?
  private(set) var avatarImportFailed = false
  public private(set) var isImportingAvatar = false
  private(set) var validationError: ValidationError?
  let editor = CommunityEditorViewModel(
    source: "",
    characterLimit: UserDescription.maxLength,
    allowsPhotos: false
  )

  public init(profile: ProfileInfo? = nil) { self.initialProfile = profile }

  public var hasChanges: Bool {
    guard let original else { return false }
    if case .original = avatar { return values != original || !interest.isEmpty }
    return true
  }

  public var hasInvalidInput: Bool {
    ProfileFormWords.normalize(name).utf16.count > Nickname.maxLength
      || bioLength > UserDescription.maxLength
      || interestError != nil
  }

  var nameInput: String {
    get { name }
    set { updateName(newValue) }
  }

  var interestInput: String {
    get { interest }
    set { updateInterest(newValue) }
  }

  var description: String { editor.markdown }
  var isDescriptionOverLimit: Bool { bioLength > UserDescription.maxLength }
  var bioLimit: Int { UserDescription.maxLength }
  var bioLength: Int { description.utf16.count }
  var canAddMoreInterests: Bool { interests.count < Constants.interestLimit }
  var canAddInterest: Bool { canAddMoreInterests && !interest.isEmpty }
  var isAboutPresented: Bool { destination?.id == .aboutEditor }
  var canRemoveAvatar: Bool { previewAvatarData != nil || avatarURL != nil }
  var previewAvatarData: Data? {
    if case let .uploaded(data, _) = avatar { return data }
    return nil
  }
  var avatarURL: URL? {
    if case .original = avatar { return initialProfile?.avatarUrl }
    return nil
  }
  var websiteEditor: LinkEditorViewModel? {
    if case let .website(editor) = destination { return editor }
    return nil
  }
  var aboutDestination: Destination? {
    get { isAboutPresented ? destination : nil }
    set { if isAboutPresented { destination = nil } }
  }
  var isAvatarPickerPresented: Bool {
    get { destination?.id == .avatarPicker }
    set { if !newValue, destination?.id == .avatarPicker { destination = nil } }
  }

  public func start() {
    guard original == nil else { return }
    name = ProfileFormWords.normalize(initialProfile?.nickname.string ?? "")
    website = initialProfile?.socialUrl?.absoluteString ?? ""
    interests = initialProfile?.interests.map(\.string) ?? []
    editor.loadSource(initialProfile?.description.string ?? "")
    editor.onChange = { [weak self] in self?.updateValidation() }
    original = values
    updateValidation()
  }

  func updateName(_ value: String) {
    name = ProfileFormWords.normalize(value, preservingTrailingSpace: true)
    updateValidation()
  }

  func normalizedNameEdit(in range: NSRange, with replacement: String) -> String {
    let proposed = ProfileFormWords.replacing(in: name, range: range, with: replacement)
    return ProfileFormWords.normalize(proposed, preservingTrailingSpace: true)
  }

  func normalizedInterestEdit(in range: NSRange, with replacement: String) -> String {
    let proposed = ProfileFormWords.replacing(in: interest, range: range, with: replacement)
    return proposed.components(separatedBy: ",")
      .map { ProfileFormWords.normalize($0, preservingTrailingSpace: true) }.joined(separator: ",")
  }

  func nameFocusChanged(_ focused: Bool) {
    if !focused { name = ProfileFormWords.normalize(name) }
  }

  func updateInterest(_ value: String) {
    let parts = value.components(separatedBy: ",")
    interest = parts.map { ProfileFormWords.normalize($0, preservingTrailingSpace: true) }
      .joined(separator: ",")
    interestError = nil
    guard validateInterests(parts) else { return }
    guard parts.count > 1 else { return }
    appendInterests(Array(parts.dropLast()))
    interest = ProfileFormWords.normalize(parts.last ?? "", preservingTrailingSpace: true)
  }

  func interestFocusChanged(_ focused: Bool) {
    if !focused { interest = interest.trimmingCharacters(in: .whitespacesAndNewlines) }
  }

  func addInterest() {
    let parts = interest.components(separatedBy: ",")
    guard validateInterests(parts) else { return }
    appendInterests(parts)
    interest = ""
    interestError = nil
  }

  func removeInterest(_ value: String) {
    interests.removeAll { $0 == value }
    _ = validateInterests(interest.components(separatedBy: ","))
  }

  func openAboutEditor() { destination = .aboutEditor }
  func openAvatarPicker() {
    guard !isImportingAvatar else { return }
    destination = .avatarPicker
  }
  func removeAvatar() {
    guard !isImportingAvatar else { return }
    avatar = initialProfile?.avatarUrl == nil ? .original : .removed
    avatarImportFailed = false
  }

  func openWebsiteEditor() {
    let editor = LinkEditorViewModel(
      address: website,
      limit: SocialLink.maxLength
    ) { [weak self] url in
      self?.website = url?.absoluteString ?? ""
      self?.updateValidation()
      self?.destination = nil
    }
    destination = .website(editor)
  }
  func cancelWebsiteEditing() { if case .website = destination { destination = nil } }

  func importAvatar(_ item: PhotosPickerItem) async {
    guard !isImportingAvatar else { return }
    isImportingAvatar = true
    avatarImportFailed = false
    defer { isImportingAvatar = false }
    do {
      let uploaded = try await service.importAvatar(selection: item)
      try Task.checkCancellation()
      avatar = .uploaded(uploaded.previewData, uploaded.descriptor)
    } catch is CancellationError {
      return
    } catch {
      avatarImportFailed = true
    }
  }

  public func prepareSubmission() -> ProfileFormSubmission? {
    attemptedSubmission = true
    name = ProfileFormWords.normalize(name)
    if let url = websiteURL { website = url.absoluteString }
    addInterest()
    updateValidation()
    guard validationError == nil, interestError == nil else { return nil }
    guard let nickname = try? Nickname(name),
      let bio = try? UserDescription(description),
      let typedInterests = try? interests.map(Interest.init)
    else { return nil }
    return .init(
      nickname: nickname,
      description: bio,
      interests: typedInterests,
      avatar: avatarChange,
      socialLink: website.isEmpty ? nil : try? SocialLink(website)
    )
  }
}

private extension ProfileFormViewModel {
  private struct Values: Equatable {
    let name: String
    let description: String
    let interests: [String]
    let website: String
  }
  private enum Avatar { case original, removed, uploaded(Data, FileDescriptor) }

  private var websiteURL: URL? { WebLinks.normalizedURL(from: website) }
  private var websiteLength: Int { websiteURL?.absoluteString.utf16.count ?? website.utf16.count }

  private var values: Values {
    .init(name: name, description: description, interests: interests, website: website)
  }

  private var avatarChange: ProfileAvatarChange {
    switch avatar {
    case .original: .unchanged
    case .removed: .removed
    case let .uploaded(_, descriptor): .uploaded(descriptor)
    }
  }

  private func updateValidation() {
    if ProfileFormWords.normalize(name).utf16.count > Nickname.maxLength {
      validationError = .nameTooLong
    } else if bioLength > UserDescription.maxLength {
      validationError = .bioTooLong
    } else if attemptedSubmission && websiteLength > SocialLink.maxLength {
      validationError = .websiteTooLong
    } else if attemptedSubmission && !website.isEmpty && websiteURL == nil {
      validationError = .websiteInvalid
    } else if attemptedSubmission && name.isEmpty {
      validationError = .nameRequired
    } else if attemptedSubmission
      && description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      validationError = .bioRequired
    } else {
      validationError = nil
    }
  }

  private func validateInterests(_ parts: [String]) -> Bool {
    let values = parts.map { ProfileFormWords.normalize($0) }.filter { !$0.isEmpty }
    if values.contains(where: { $0.utf16.count > Interest.maxLength }) {
      interestError = .tooLong
      return false
    }
    var unique = Set(interests.map { $0.lowercased() })
    let addedCount = values.reduce(0) { count, value in
      count + (unique.insert(value.lowercased()).inserted ? 1 : 0)
    }
    guard interests.count + addedCount <= Constants.interestLimit else {
      interestError = .tooMany
      return false
    }
    interestError = nil
    return true
  }

  private func appendInterests(_ parts: [String]) {
    for part in parts {
      let value = ProfileFormWords.normalize(part)
      guard !value.isEmpty,
        !interests.contains(where: { $0.lowercased() == value.lowercased() })
      else { continue }
      interests.append(value)
    }
  }
}

private enum Constants {
  static let interestLimit = 100
}
