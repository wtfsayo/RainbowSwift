import XCTest

/// Drives the running app through every screen and screenshots each one.
final class ScreenWalkerUITest: XCTestCase {
  var app: XCUIApplication!

  override func setUp() {
    continueAfterFailure = true
    app = XCUIApplication()
    app.launch()
  }

  func testWalkAllScreens() {
    // 1. Welcome
    snap("01-welcome")

    // 2. Create wallet sheet
    app.buttons["Create a new wallet"].firstMatch.tap()
    snap("02-create-intro")

    // Continue → backup reveal
    app.buttons["Continue"].firstMatch.tap()
    snap("03-backup-hidden")

    app.buttons["Reveal backup phrase"].firstMatch.tap()
    snap("04-backup-revealed")

    app.buttons["I wrote it down"].firstMatch.tap()

    // Sheet dismisses straight into the wallet (empty-wallet state for a fresh address)
    _ = app.buttons["copy-button"].firstMatch.waitForExistence(timeout: 8)
    usleep(2_000_000) // let price/chart load into the ETH card
    snap("05-wallet-home")

    // Copy → toast
    app.buttons["copy-button"].firstMatch.tap()
    snap("05b-address-copied")

    // Scroll to the lower empty-wallet cards
    app.swipeUp()
    usleep(1_500_000) // let deceleration and the copied toast finish
    snap("05c-wallet-home-scrolled")
    app.swipeDown()

    // Receive card QR orb → receive sheet
    app.buttons["My QR Code"].firstMatch.tap()
    snap("06-receive")
    app.buttons["Close"].firstMatch.tap()

    // Send flow
    app.buttons["send-button"].firstMatch.tap()
    snap("08-send-token-picker")

    // Pick first token (ETH row)
    let ethInPicker = app.images["send-asset-ETH"].firstMatch
    if ethInPicker.waitForExistence(timeout: 3) {
      ethInPicker.tap()
      snap("09-send-amount")

      // Type amount
      let amountField = app.textFields.firstMatch
      if amountField.waitForExistence(timeout: 3) {
        amountField.tap()
        amountField.typeText("0.5")
      }
      snap("10-send-amount-filled")

      // Fresh wallet holds 0 ETH: Rainbow-style guard blocks the send before review.
      let blocked = app.buttons["Insufficient ETH"].firstMatch
      XCTAssertTrue(blocked.waitForExistence(timeout: 3), "zero-balance send was not blocked")
      XCTAssertFalse(blocked.isEnabled)
      app.buttons["Cancel"].firstMatch.tap()
    }

    // Discover tab
    app.buttons["tab-bar-icon-Discover"].firstMatch.tap()
    snap("14-discover")

    // Profile tab
    app.buttons["tab-bar-icon-Profile"].firstMatch.tap()
    snap("15-profile")
  }

  private func snap(_ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    usleep(600_000) // settle animations between steps
  }
}
