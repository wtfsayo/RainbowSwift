import XCTest
@testable import RainbowSwift

final class WalletStoreTests: XCTestCase {
  func testWalletPersistenceSelectionRenameAndRemoval() throws {
    let suite = "WalletStoreTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let service = WalletService(keychainService: suite, authenticate: { nil })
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

    let restoredService = WalletService(keychainService: suite, authenticate: { nil })
    let restored = AppModel(defaults: defaults, walletService: restoredService)
    XCTAssertEqual(restored.wallets.count, 2)
    XCTAssertEqual(restored.account?.id, first.id)
    XCTAssertEqual(restored.account?.label, "First")
    XCTAssertEqual(try restoredService.ethereumAddress(), first.address)
    try restored.remove(first)
    XCTAssertEqual(restored.account?.id, second.id)
    XCTAssertEqual(try restoredService.ethereumAddress(), second.address)
    let reopened = AppModel(defaults: defaults, walletService: WalletService(keychainService: suite, authenticate: { nil }))
    XCTAssertEqual(reopened.wallets.map(\.id), [second.id])
    XCTAssertEqual(reopened.selectedAccountID, second.id)
    try restored.remove(second)
    XCTAssertNil(restored.account)
    XCTAssertFalse(restored.onboardingComplete)
  }

  func testSigningFollowsSelectedAccountAndWatchCannotSign() async throws {
    let suite = "WalletStoreTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let service = WalletService(keychainService: suite, authenticate: { nil })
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
    let secondSignature = try await service.sign(input)
    app.select(first)
    let firstSignature = try await service.sign(input)
    XCTAssertNotEqual(firstSignature, secondSignature)
    app.select(second)
    let selectedSecondSignature = try await service.sign(input)
    XCTAssertEqual(selectedSecondSignature, secondSignature)
    let scoped = service.accountWallet(for: first)
    let scopedSignature = try await DelegationSigner(wallet: scoped).signCall(input, account: first.address)
    XCTAssertEqual(scopedSignature, firstSignature)
    XCTAssertEqual(try service.ethereumAddress(), second.address)
    app.watch(address: "0x1111111111111111111111111111111111111111")
    do {
      _ = try await service.sign(input)
      XCTFail("Expected watch account signing to fail")
    } catch {}
    app.select(first)
    let selectedFirstSignature = try await service.sign(input)
    XCTAssertEqual(selectedFirstSignature, firstSignature)
  }

  func testDerivedAccountRestoresAndSignsWithItsOwnIndex() async throws {
    let suite = "WalletStoreTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    let service = WalletService(keychainService: suite, authenticate: { nil })
    defer { defaults.removePersistentDomain(forName: suite) }
    let app = AppModel(defaults: defaults, walletService: service)
    try app.importWallet(mnemonic: "test test test test test test test test test test test junk")
    let first = try XCTUnwrap(app.account)
    let group = try XCTUnwrap(first.groupID)
    try await app.createAccount(inGroup: group)
    let second = try XCTUnwrap(app.account)
    defer {
      try? service.removeSecret(for: first.id)
      try? service.removeSecret(for: second.id)
    }
    XCTAssertEqual(second.address.lowercased(), "0x70997970c51812dc3a010c7d01b50e0d17dc79c8")
    let restoredService = WalletService(keychainService: suite, authenticate: { nil })
    let restored = AppModel(defaults: defaults, walletService: restoredService)
    XCTAssertEqual(try restoredService.ethereumAddress().lowercased(), second.address.lowercased())
    restored.select(first)
    XCTAssertEqual(try restoredService.ethereumAddress().lowercased(), first.address.lowercased())
    restored.select(second)
    XCTAssertEqual(try restoredService.ethereumAddress().lowercased(), second.address.lowercased())
  }
  func testSecretAccessRequiresAuthenticationAndHonorsCancellation() async throws {
    let suite = "WalletStoreTests.\(UUID().uuidString)"
    var allowed = true
    var prompts = 0
    let service = WalletService(keychainService: suite) {
      prompts += 1
      if !allowed { throw WalletError.authenticationFailed }
      return nil
    }
    try service.importWallet(mnemonic: "test test test test test test test test test test test junk")
    let address = try service.ethereumAddress()
    let account = Account(address: address)
    defer { try? service.removeSecret(for: account.id) }
    try service.saveSelectedSecret(for: account.id)
    service.selectAccount(account)
    XCTAssertEqual(try service.ethereumAddress(), address)
    XCTAssertEqual(prompts, 0)
    allowed = false
    do {
      _ = try await service.authenticatedSecret()
      XCTFail("Expected mnemonic authentication to fail")
    } catch {}
    do {
      _ = try await service.signingKey()
      XCTFail("Expected signing key authentication to fail")
    } catch {}
    XCTAssertEqual(prompts, 2)
    allowed = true
    guard case .mnemonic(let mnemonic) = try await service.authenticatedSecret() else {
      return XCTFail("Expected mnemonic secret")
    }
    XCTAssertFalse(mnemonic.isEmpty)
    _ = try await service.signingKey()
    XCTAssertEqual(prompts, 4)
  }
}
