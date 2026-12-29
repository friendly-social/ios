public enum ProfileAvatarChange: Sendable {
  case unchanged
  case removed
  case uploaded(FileDescriptor)
}
