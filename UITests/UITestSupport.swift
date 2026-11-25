import XCTest

/// Fixed public addresses used by UI and live tests.
enum UITestAddresses {
  /// nick.eth: GetAssetUpdates returns assets for it (none for vitalik.eth).
  static let balances = "0xb8c2C29ee19D8307cb7255e1Cd9CbDE883A267d5"
  /// vitalik.eth: ListTransactions returns history.
  static let transactions = "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045"
}

extension XCUIApplication {
  /// Launches straight into the wallet, watching `address` (RootView's `UITestWatchAddress` hook).
  static func watching(_ address: String) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += ["-IS_TEST", "YES", "-UITestWatchAddress", address]
    app.launch()
    return app
  }

  static func launchedForTest() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += ["-IS_TEST", "YES"]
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

  /// Drags the presented sheet down from its grabber, the way a user dismisses it.
  func dismissSheet() {
    coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08))
      .press(forDuration: 0.1, thenDragTo: coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
  }
}
