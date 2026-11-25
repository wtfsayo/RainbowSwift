import XCTest
@testable import RainbowSwift

final class WalletStoreTests: XCTestCase {
  func testWalletPersistenceSelectionRenameAndRemoval() throws {
    let suite = "WalletStoreTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let service = WalletService(keychainService: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let app = AppModel(defaults: defaults, walletService: service)
    try app.createWallet()
    let first = try XCTUnwrap(app.account)
    try app.createWallet()
    let second = try XCTUnwrap(app.account)
    defer {
      try? service.removeSecret(for: first.id)
      try? service.removeSecret(for: second.id)
    }
    XCTAssertEqual(app.wallets.count, 2)
    app.rename(first, label: "First")
    app.select(first)

    let restoredService = WalletService(keychainService: suite)
    let restored = AppModel(defaults: defaults, walletService: restoredService)
    XCTAssertEqual(restored.wallets.count, 2)
    XCTAssertEqual(restored.account?.id, first.id)
    XCTAssertEqual(restored.account?.label, "First")
    XCTAssertEqual(try restoredService.ethereumAddress(), first.address)
    try restored.remove(first)
    XCTAssertEqual(restored.account?.id, second.id)
    XCTAssertEqual(try restoredService.ethereumAddress(), second.address)
    let reopened = AppModel(defaults: defaults, walletService: WalletService(keychainService: suite))
    XCTAssertEqual(reopened.wallets.map(\.id), [second.id])
    XCTAssertEqual(reopened.selectedAccountID, second.id)
    try restored.remove(second)
    XCTAssertNil(restored.account)
    XCTAssertFalse(restored.onboardingComplete)
  }

  func testSigningFollowsSelectedAccountAndWatchCannotSign() throws {
    let suite = "WalletStoreTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let service = WalletService(keychainService: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let app = AppModel(defaults: defaults, walletService: service)
    try app.createWallet()
    let first = try XCTUnwrap(app.account)
    try app.createWallet()
    let second = try XCTUnwrap(app.account)
    defer {
      try? service.removeSecret(for: first.id)
      try? service.removeSecret(for: second.id)
    }
    let input = try TransferSigner.nativeInput(to: first.address, amountUnits: "1", gasPriceWei: "1", gasLimit: 21000, nonce: 0, chainId: 11155111)
    let secondSignature = try service.sign(input)
    app.select(first)
    let firstSignature = try service.sign(input)
    XCTAssertNotEqual(firstSignature, secondSignature)
    app.select(second)
    XCTAssertEqual(try service.sign(input), secondSignature)
    app.watch(address: "0x1111111111111111111111111111111111111111")
    XCTAssertThrowsError(try service.sign(input))
    app.select(first)
    XCTAssertEqual(try service.sign(input), firstSignature)
  }

  func testDerivedAccountRestoresAndSignsWithItsOwnIndex() throws {
    let suite = "WalletStoreTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let service = WalletService(keychainService: suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let app = AppModel(defaults: defaults, walletService: service)
    try app.importWallet(mnemonic: "test test test test test test test test test test test junk")
    let first = try XCTUnwrap(app.account)
    let group = try XCTUnwrap(first.groupID)
    try app.createAccount(inGroup: group)
    let second = try XCTUnwrap(app.account)
    defer {
      try? service.removeSecret(for: first.id)
      try? service.removeSecret(for: second.id)
    }
    XCTAssertEqual(second.address.lowercased(), "0x70997970c51812dc3a010c7d01b50e0d17dc79c8")
    let restoredService = WalletService(keychainService: suite)
    let restored = AppModel(defaults: defaults, walletService: restoredService)
    XCTAssertEqual(try restoredService.ethereumAddress().lowercased(), second.address.lowercased())
    restored.select(first)
    XCTAssertEqual(try restoredService.ethereumAddress().lowercased(), first.address.lowercased())
    restored.select(second)
    XCTAssertEqual(try restoredService.ethereumAddress().lowercased(), second.address.lowercased())
  }
}
