import XCTest

final class OnboardingUITests: XCTestCase {
  /// Welcome → "I already have one" → add-wallet sheet (restore / import / hardware / watch) → watch → profile → wallet.
  func testWatchWalletOnboarding() {
    let app = XCUIApplication.launchedForTest()

    let welcome = app.descendants(matching: .any)["welcome-screen"].firstMatch
    XCTAssertTrue(welcome.waitForExistence(timeout: 10), "Welcome screen should appear on a fresh launch")
    app.snap("01-welcome", in: self)

    let alreadyHaveWallet = app.buttons["already-have-wallet-button"]
    XCTAssertTrue(alreadyHaveWallet.waitForExistence(timeout: 10), "Existing-wallet button should be available")
    alreadyHaveWallet.tap()
    let watchWallet = app.buttons["watch-address-button"]
    XCTAssertTrue(watchWallet.waitForExistence(timeout: 10), "Add-wallet sheet should offer Watch a wallet")
    XCTAssertTrue(app.buttons["restore-with-key-button"].exists, "First-wallet sheet should offer import")
    XCTAssertTrue(app.buttons["connect-hardware-wallet-button"].exists, "Hardware wallets default on (HARDWARE_WALLETS)")
    app.snap("02-add-wallet", in: self)

    watchWallet.tap()
    XCTAssertTrue(app.staticTexts["Watch an address"].waitForExistence(timeout: 10), "Watch address sheet should appear")
    app.snap("03-watch-sheet", in: self)
    let address = app.textFields["import-sheet-input"]
    XCTAssertTrue(address.waitForExistence(timeout: 10), "Address input should be available")
    address.tap()
    address.typeText(UITestAddresses.balances)
    let continueButton = app.buttons["import-sheet-button"]
    XCTAssertTrue(continueButton.waitForExistence(timeout: 10), "Continue should appear after entering an address")
    XCTAssertEqual(continueButton.label, "Continue")
    continueButton.tap()

    let importWallet = app.buttons["Import Wallet"]
    XCTAssertTrue(importWallet.waitForExistence(timeout: 30), "Wallet profile modal should appear")
    app.snap("04-wallet-profile", in: self)
    importWallet.tap()
    app.handleOptionalNotificationPermission(in: self, snapName: "04b-notification-permission")
    let coinRow = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH %@", "balance-coin-row-")).firstMatch
    XCTAssertTrue(coinRow.waitForExistence(timeout: 30), "Expected at least one wallet asset after onboarding")
  }

  /// Welcome → "Get a new wallet" (WelcomeScreen.tsx onCreateWallet) → navigateAfterOnboarding → wallet.
  func testCreateWalletOnboarding() {
    let app = XCUIApplication.launchedForTest()
    let newWallet = app.buttons["new-wallet-button"]
    XCTAssertTrue(newWallet.waitForExistence(timeout: 10), "Get a new wallet should be available")
    newWallet.tap()
    app.handleOptionalNotificationPermission(in: self, snapName: "01b-notification-permission-create")
    let profileName = app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier BEGINSWITH %@", "profile-name-")).firstMatch
    XCTAssertTrue(profileName.waitForExistence(timeout: 30), "A new wallet should land on the wallet screen")
    app.snap("01c-new-wallet-home", in: self)
  }
}
