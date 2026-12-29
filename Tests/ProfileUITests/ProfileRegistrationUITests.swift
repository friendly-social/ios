import Foundation
import XCTest

@MainActor
final class ProfileRegistrationUITests: XCTestCase {
  func testNameNormalizesSpacesAndDoneDismissesTheKeyboard() throws {
    let app = try registrationApp()
    let name = app.textViews["profileForm.name"]
    XCTAssertTrue(name.waitForExistence(timeout: 5))
    name.tap()
    name.typeText("  Mira   Willow\n")
    XCTAssertEqual(name.value as? String, "Mira Willow")
    XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
    attachScreenshot(app, name: "Registration — name normalization")
  }

  func testCommaAddsInterestsAndReturnKeepsTheKeyboardOpen() throws {
    let app = try registrationApp()
    let input = app.textFields["profile.interest.input"]
    input.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    input.tap()
    input.typeText("film,coffee,walks")
    attachScreenshot(app, name: "Interests — after typing")
    XCTAssertEqual(removalButtons(app).count, 2)
    XCTAssertEqual(input.value as? String, "walks")
    input.typeText("\n")
    XCTAssertEqual(removalButtons(app).count, 3)
    XCTAssertTrue(app.keyboards.firstMatch.exists)
    attachScreenshot(app, name: "Registration — interest entry")
  }

  func testWebsiteAlertExplainsInvalidInputAndAppliesAValidAddress() throws {
    let app = try registrationApp()
    app.buttons["profileForm.website"].tap()
    let address = app.alerts.textFields.firstMatch
    XCTAssertTrue(address.waitForExistence(timeout: 5))
    address.tap()
    address.typeText("bad")
    XCTAssertFalse(app.alerts.buttons["Apply"].isEnabled)
    let error = app.alerts.staticTexts["Enter a valid website or social profile link."]
    XCTAssertTrue(error.waitForExistence(timeout: 3))
    address.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3))
    address.typeText("github.com/friendly-social")
    address.tap()
    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
    XCTAssertTrue(app.alerts.buttons["Apply"].isEnabled)
    let apply = app.alerts.buttons["Apply"]
    XCTAssertTrue(apply.isHittable)
    apply.tap()
    XCTAssertTrue(app.alerts.firstMatch.waitForNonExistence(timeout: 5))
    XCTAssertTrue(
      app.buttons["profileForm.website"].label.contains("https://github.com/friendly-social"),
      app.buttons["profileForm.website"].label
    )
    attachScreenshot(app, name: "Registration — applied website")
  }

  func testExpandedAboutUsesTheRealEditorAndRetainsTheDraft() throws {
    let app = try registrationApp()
    let inline = app.textViews["community.richEditor"]
    inline.tap()
    inline.typeText("Hello ")
    app.buttons["profileForm.expandAbout"].tap()
    XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 5))
    XCTAssertFalse(app.buttons["community.addPhoto"].exists)
    let expanded = app.textViews["community.richEditor"]
    expanded.tap()
    expanded.typeText("world")
    XCTAssertTrue(app.staticTexts["community.characterCount"].exists)
    attachScreenshot(app, name: "Expanded About editor")
    app.navigationBars["About"].buttons["Done"].tap()
    XCTAssertTrue(app.buttons["profileForm.expandAbout"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.textViews["community.richEditor"].value as? String, "Hello world")
    app.buttons["profileForm.expandAbout"].tap()
    XCTAssertTrue(app.navigationBars["About"].waitForExistence(timeout: 5))
    app.navigationBars["About"].buttons["Close"].tap()
    XCTAssertTrue(app.buttons["profileForm.expandAbout"].waitForExistence(timeout: 5))
    XCTAssertEqual(app.textViews["community.richEditor"].value as? String, "Hello world")
  }
}

private extension ProfileRegistrationUITests {
  private func registrationApp() throws -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launch()
    let signUp = app.buttons["Sign Up"]
    guard signUp.waitForExistence(timeout: 5) else {
      throw XCTSkip("Run registration checks on a signed-out QA simulator.")
    }
    signUp.tap()
    XCTAssertTrue(app.buttons["Close registration"].waitForExistence(timeout: 5))
    return app
  }

  private func removalButtons(_ app: XCUIApplication) -> XCUIElementQuery {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Remove "))
  }

  private func attachScreenshot(_ app: XCUIApplication, name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
