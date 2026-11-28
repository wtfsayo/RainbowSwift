import XCTest

final class ScreenWalkerUITest: XCTestCase {
  func testWatchedWalletWalk() throws {
    var app = XCUIApplication.watching(UITestAddresses.balances)
    let coinRow = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH %@", "balance-coin-row-")).firstMatch
    XCTAssertTrue(coinRow.waitForExistence(timeout: 30), "Expected at least one wallet asset")
    app.snap("05-wallet-home", in: self)

    coinRow.tap()
    let expanded = app.descendants(matching: .any)["expanded-asset-sheet"].firstMatch
    XCTAssertTrue(expanded.waitForExistence(timeout: 10), "Coin row should open the expanded asset sheet")
    app.snap("09-expanded-asset", in: self)
    app.dismissSheet(expanded)
    XCTAssertTrue(expanded.waitForNonExistence(timeout: 10), "Expanded asset sheet should dismiss")

    // ProfileNameRow navigates to CHANGE_WALLET_SHEET; the avatar follows useOnAvatarPress (profile/avatar menu).
    // Two ProfileNameRows exist (header + navbar title faded to opacity 0 until scroll): tap the visible one.
    let nameRows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "profile-name-"))
    XCTAssertTrue(nameRows.firstMatch.waitForExistence(timeout: 10), "Profile name row should be available")
    let nameRow = try XCTUnwrap(nameRows.allElementsBoundByIndex.first { $0.isHittable }, "A visible profile name row")
    nameRow.tap()
    let changeWallet = app.descendants(matching: .any)["change-wallet-sheet"].firstMatch
    XCTAssertTrue(changeWallet.waitForExistence(timeout: 10), "Name row should open the wallet switcher")
    app.snap("10-change-wallet", in: self)
    app.dismissSheet(changeWallet)
    XCTAssertTrue(changeWallet.waitForNonExistence(timeout: 10), "Wallet switcher should dismiss")

    app.buttons["settings-menu"].tap()
    let settingsItem = app.buttons["Settings"]
    XCTAssertTrue(settingsItem.waitForExistence(timeout: 10), "Settings should be in the menu")
    settingsItem.tap()
    let settingsSheet = app.descendants(matching: .any)["settings-sheet"].firstMatch
    XCTAssertTrue(settingsSheet.waitForExistence(timeout: 10), "Settings sheet should appear")
    app.snap("11-settings", in: self)
    app.dismissSheet(settingsSheet)
    XCTAssertTrue(settingsSheet.waitForNonExistence(timeout: 10), "Settings sheet should dismiss")

    let settings = app.buttons["settings-menu"]
    XCTAssertTrue(settings.waitForExistence(timeout: 10), "Settings menu should be available")
    settings.tap()
    let qrCode = app.buttons["My QR Code"]
    XCTAssertTrue(qrCode.waitForExistence(timeout: 10), "My QR Code should be in the settings menu")
    qrCode.tap()
    let receive = app.descendants(matching: .any)["receive-modal"].firstMatch
    XCTAssertTrue(receive.waitForExistence(timeout: 10), "Receive sheet should appear")
    app.snap("06-receive", in: self)
    app.dismissSheet(receive)
    XCTAssertTrue(receive.waitForNonExistence(timeout: 10), "Receive sheet should dismiss")

    let send = app.buttons["send-button"]
    XCTAssertTrue(send.waitForExistence(timeout: 10), "Send button should be available")
    send.tap()
    let watching = app.alerts.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Watching")).firstMatch
    XCTAssertTrue(watching.waitForExistence(timeout: 10), "Watching-mode alert should appear")
    // ProfileActionButtonsRow.tsx:171-180: a read-only wallet gets watchingAlert() instead of SEND_FLOW.
    XCTAssertFalse(app.descendants(matching: .any)["send-sheet"].firstMatch.exists, "Send must not open for a watched wallet")
    app.snap("08-send-watching", in: self)
    app.alerts.buttons["Nevermind"].tap()

    app.terminate()
    app = XCUIApplication.watching(UITestAddresses.transactions)

    let activity = app.buttons["tab-bar-icon-ProfileScreen"]
    XCTAssertTrue(activity.waitForExistence(timeout: 10), "Activity tab should be available after dismissing Send")
    // RN useShowSportsTab.ts and SwipeNavigator.tsx: IS_TEST selects Activity instead of Sports.
    XCTAssertFalse(app.buttons["activity-button"].exists, "Activity is a tab in test mode")
    XCTAssertFalse(app.buttons["tab-bar-icon-SportsScreen"].exists, "Sports is disabled in test mode")
    activity.tap()
    XCTAssertTrue(app.descendants(matching: .any)["wallet-activity-list"].firstMatch.waitForExistence(timeout: 10))
    let transaction = app.descendants(matching: .any)["transaction-row"].firstMatch
    XCTAssertTrue(transaction.waitForExistence(timeout: 30), "Expected at least one activity transaction")
    app.snap("15-activity", in: self)
    transaction.tap()
    let details = app.descendants(matching: .any)["transaction-details-sheet"].firstMatch
    XCTAssertTrue(details.waitForExistence(timeout: 10), "Transaction row should open its details")
    app.snap("15b-transaction-details", in: self)
    app.dismissSheet(details)
    XCTAssertTrue(details.waitForNonExistence(timeout: 10), "Transaction details should dismiss")

    for (tab, route, screenID, screenshot) in [("Discover", "DiscoverScreen", "discover-home", "14-discover"), ("Browser", "DappBrowserScreen", "browser-screen", "16-browser")] {
      let button = app.buttons["tab-bar-icon-\(route)"]
      XCTAssertTrue(button.waitForExistence(timeout: 10), "\(tab) tab should be available")
      button.tap()
      XCTAssertTrue(app.descendants(matching: .any)[screenID].firstMatch.waitForExistence(timeout: 10),
                    "\(tab) scene should be shown")
      app.snap(screenshot, in: self)
    }
  }
}
