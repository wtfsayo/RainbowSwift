import XCTest

final class LanguageUITests: XCTestCase {
  /// Settings → Language switches the app language live (source: SettingsSheet LanguageSection), without dismissing the sheet.
  func testLanguageSwitchUpdatesLive() {
    let app = XCUIApplication.watching(UITestAddresses.balances)
    let menu = app.buttons["settings-menu"]
    XCTAssertTrue(menu.waitForExistence(timeout: 30), "Settings menu should be available")
    menu.tap()
    let settingsItem = app.buttons["Settings"]
    XCTAssertTrue(settingsItem.waitForExistence(timeout: 10), "Settings should be in the menu")
    settingsItem.tap()
    let settingsSheet = app.descendants(matching: .any)["settings-sheet"].firstMatch
    XCTAssertTrue(settingsSheet.waitForExistence(timeout: 10), "Settings sheet should appear")

    app.staticTexts["Language"].firstMatch.tap()
    let spanish = app.buttons["Español"].firstMatch
    XCTAssertTrue(spanish.waitForExistence(timeout: 10), "Language list should list Español")
    spanish.tap()
    XCTAssertTrue(app.staticTexts["Idioma"].firstMatch.waitForExistence(timeout: 10), "Language page title should switch to Spanish live")
    XCTAssertTrue(settingsSheet.exists, "Switching language must not dismiss Settings")

    app.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Configuraciones"].firstMatch.waitForExistence(timeout: 10), "Settings title should be Spanish")
    app.snap("11b-settings-spanish", in: self)
  }
}
