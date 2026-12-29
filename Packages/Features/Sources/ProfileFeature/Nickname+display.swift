import Models

extension Nickname {
  func displayName(isFrozen: Bool) -> String {
    isFrozen ? string + " ❄️" : string
  }
}
