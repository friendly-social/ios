import Models
import Testing

struct ProfileValueLimitsTests {
  @Test(arguments: ["a", "🙂", "e\u{301}"])
  func nicknameUsesTheServersUTF16Limit(_ character: String) throws {
    let value = String(repeating: character, count: Nickname.maxLength / character.utf16.count)
    #expect(try Nickname(value).string == value)
    #expect(throws: Nickname.Error.self) { try Nickname(value + character) }
  }

  @Test(arguments: ["a", "🙂", "e\u{301}"])
  func interestUsesTheServersUTF16Limit(_ character: String) throws {
    let value = String(repeating: character, count: Interest.maxLength / character.utf16.count)
    #expect(try Interest(value).string == value)
    #expect(throws: Interest.Error.self) { try Interest(value + character) }
  }

  @Test(arguments: ["a", "🙂", "e\u{301}"])
  func socialLinkUsesTheServersUTF16Limit(_ character: String) throws {
    let value = String(repeating: character, count: SocialLink.maxLength / character.utf16.count)
    #expect(try SocialLink(value).string == value)
    #expect(throws: SocialLink.Error.self) { try SocialLink(value + character) }
  }
}
