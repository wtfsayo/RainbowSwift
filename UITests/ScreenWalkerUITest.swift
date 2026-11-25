import XCTest

final class ScreenWalkerUITest: XCTestCase {
  func testWatchedWalletWalk() {
    let app = XCUIApplication.watching(UITestAddresses.balances)
    let coinRow = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH %@", "balance-coin-row-")).firstMatch
    XCTAssertTrue(coinRow.waitForExistence(timeout: 30), "Expected at least one wallet asset")
    app.snap("05-wallet-home", in: self)

    let settings = app.buttons["settings-menu"]
    XCTAssertTrue(settings.waitForExistence(timeout: 10), "Settings menu should be available")
    settings.tap()
    let qrCode = app.buttons["My QR Code"]
    XCTAssertTrue(qrCode.waitForExistence(timeout: 10), "My QR Code should be in the settings menu")
    qrCode.tap()
    let receive = app.descendants(matching: .any)["receive-modal"].firstMatch
    XCTAssertTrue(receive.waitForExistence(timeout: 10), "Receive sheet should appear")
    app.snap("06-receive", in: self)
    app.dismissSheet()
    XCTAssertTrue(receive.waitForNonExistence(timeout: 10), "Receive sheet should dismiss")

    let send = app.buttons["send-button"]
    XCTAssertTrue(send.waitForExistence(timeout: 10), "Send button should be available")
    send.tap()
    let watching = app.alerts.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Watching")).firstMatch
    XCTAssertTrue(watching.waitForExistence(timeout: 10), "Watching-mode alert should appear")
    let sendSheet = app.descendants(matching: .any)["send-sheet"].firstMatch
    XCTAssertTrue(sendSheet.exists, "Send sheet should exist behind the watching alert")
    app.snap("08-send-watching", in: self)
    app.alerts.buttons["Nevermind"].tap()

    let activity = app.buttons["activity-button"]
    XCTAssertTrue(activity.waitForExistence(timeout: 10), "Activity button should be available after dismissing Send")
    activity.tap()
    let transaction = app.descendants(matching: .any)["transaction-row"].firstMatch
    XCTAssertTrue(transaction.waitForExistence(timeout: 30), "Expected at least one activity transaction")
    app.snap("15-activity", in: self)
    app.buttons["Back"].tap()

    for (tab, screenshot) in [("Discover", "14-discover"), ("Browser", "16-browser"), ("Sports", "17-sports")] {
      let button = app.buttons["tab-bar-icon-\(tab)"]
      XCTAssertTrue(button.waitForExistence(timeout: 10), "\(tab) tab should be available")
      button.tap()
      XCTAssertTrue(app.descendants(matching: .any)["scene-\(tab.lowercased())"].firstMatch.waitForExistence(timeout: 10),
                    "\(tab) scene should be shown")
      app.snap(screenshot, in: self)
    }
  }
}
