import Foundation

enum ProfileFormWords {
  static func replacing(in value: String, range: NSRange, with replacement: String) -> String {
    guard let range = Range(range, in: value) else { return value }
    // iOS can replace the first space with a period when the second space is pressed.
    if replacement == ". ", value[range] == " " { return value }
    return value.replacingCharacters(in: range, with: replacement)
  }

  static func normalize(_ value: String, preservingTrailingSpace: Bool = false) -> String {
    let result = value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    if preservingTrailingSpace, !result.isEmpty, value.last?.isWhitespace == true {
      return result + " "
    }
    return result
  }
}
