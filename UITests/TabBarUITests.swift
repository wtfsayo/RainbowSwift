import XCTest

/// Verifies the tab bar against SwipeNavigator.tsx / tab-bar/dimensions.ts:
///   inset = safeBottom + 6, bar height 52 sitting `inset` above the bottom edge,
///   tabWidth = (deviceWidth - 2 * inset - 2 * 4) / numberOfTabs, buttons 44 tall starting 4 below the bar top.
final class TabBarUITests: XCTestCase {
  private let tabs = ["Wallet", "Discover", "Browser", "Activity", "Membership"]
  private let routes = ["WalletScreen", "DiscoverScreen", "DappBrowserScreen", "ProfileScreen", "RnbwMembershipScreen"]
  private let screenIDs = ["wallet-screen", "discover-home", "browser-screen", "wallet-activity-list", "rnbw-membership-screen"]
  private let icons = ["TabHome", "TabDiscover", "TabDappBrowser", "TabActivity", "TabMembership"]

  func testTabGeometryMatchesSwipeNavigator() throws {
    let app = XCUIApplication.watching(UITestAddresses.balances)
    let buttons = routes.map { app.buttons["tab-bar-icon-\($0)"] }
    XCTAssertTrue(buttons[0].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["tab-bar-icon-SportsScreen"].exists)
    for (index, button) in buttons.enumerated() {
      XCTAssertTrue(button.exists, "\(tabs[index]) tab")
      XCTAssertEqual(button.value as? String, icons[index], "\(tabs[index]) icon")
    }

    let window = app.windows.firstMatch.frame
    let frames = buttons.map(\.frame)
    let inset = frames[0].minX - window.minX - 4
    let expectedWidth = (window.width - 2 * inset - 8) / CGFloat(tabs.count)

    XCTAssertGreaterThan(inset, 6, "inset must include the bottom safe area")
    for (index, frame) in frames.enumerated() {
      XCTAssertEqual(frame.width, expectedWidth, accuracy: 0.5, "\(tabs[index]) width")
      XCTAssertEqual(frame.minX, window.minX + inset + 4 + expectedWidth * CGFloat(index), accuracy: 0.5, "\(tabs[index]) x")
      XCTAssertEqual(frame.height, 44, accuracy: 0.5, "\(tabs[index]) height")
      XCTAssertEqual(frame.minY, window.maxY - inset - 52 + 4, accuracy: 0.5, "\(tabs[index]) y")
    }
    XCTAssertEqual(frames.last!.maxX, window.maxX - inset - 4, accuracy: 0.5)
  }

  func testEachTabShowsItsScene() throws {
    let app = XCUIApplication.watching(UITestAddresses.balances)
    XCTAssertTrue(app.buttons["tab-bar-icon-WalletScreen"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.buttons["tab-bar-icon-SportsScreen"].exists)

    for (index, tab) in tabs.enumerated() {
      let button = app.buttons["tab-bar-icon-\(routes[index])"]
      button.tap()
      XCTAssertTrue(app.descendants(matching: .any)[screenIDs[index]].firstMatch.waitForExistence(timeout: 10))
      // The bar must follow the selection too (focused icon + pill), not just the scene.
      let selected = NSPredicate(format: "isSelected == true")
      expectation(for: selected, evaluatedWith: button)
      waitForExpectations(timeout: 5)
      app.snap("tab-\(tab.lowercased())", in: self)
    }
  }
}
