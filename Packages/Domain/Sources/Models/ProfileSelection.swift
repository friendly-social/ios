public enum ProfileSelection: Sendable, Hashable {
  case current
  case other(id: UserId, accessHash: UserAccessHash)
}

extension ProfileSelection {
  public func identity(for authorization: Authorization) -> (UserId, UserAccessHash) {
    switch self {
    case .current: (authorization.id, authorization.accessHash)
    case let .other(id, hash): (id, hash)
    }
  }
}
