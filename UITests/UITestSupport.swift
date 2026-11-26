import XCTest

/// Fixed public addresses used by UI and live tests.
enum UITestAddresses {
  /// nick.eth: GetAssetUpdates returns assets for it (none for vitalik.eth).
  static let balances = "0xb8c2C29ee19D8307cb7255e1Cd9CbDE883A267d5"
  /// vitalik.eth: ListTransactions returns history.
  static let transactions = "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"
}

extension XCUIApplication {
  /// Launches a fresh install straight into the wallet, watching `address`.
  static func watching(_ address: String) -> XCUIApplication {
    launchedForTest(extra: ["-UITestWatchAddress", address])
  }

  /// Launches as a fresh install in test mode (IS_TEST gates continuous animations like the RN app).
  static func launchedForTest(extra: [String] = []) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += ["-IS_TEST", "YES", "-UITestFreshInstall", "YES"] + extra
    app.launch()
    return app
  }

  /// Attaches a screenshot that survives the test run (exported by scripts/export-test-shots.sh).
  func snap(_ name: String, in testCase: XCTestCase) {
    let attachment = XCTAttachment(screenshot: screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    testCase.add(attachment)
  }

  /// Drags `sheet` down from its grabber, the way a user dismisses it; works for any detent. Full-screen sheets
  /// (ExpandedAssetSheet) put the grabber below the status bar, whose touches the system keeps, so the drag starts 8% down.
  func dismissSheet(_ sheet: XCUIElement) {
    sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
      .press(forDuration: 0.1, thenDragTo: coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
  }

  /// e2e/utils/HandleOptionalNotificationPermission.yaml: onboarding may show the full-screen notification permission
  /// screen before the wallet; dismiss it when present. Returns whether it was shown.
  @discardableResult
  func handleOptionalNotificationPermission(in testCase: XCTestCase, snapName: String? = nil) -> Bool {
    let screen = descendants(matching: .any)["notification-permission-screen"].firstMatch
    guard screen.waitForExistence(timeout: 30) else { return false }
    if let snapName { snap(snapName, in: testCase) }
    buttons["notification-permission-dismiss-button"].tap()
    return true
  }
}
