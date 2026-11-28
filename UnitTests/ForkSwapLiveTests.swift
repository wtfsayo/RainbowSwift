import Foundation
import XCTest
@testable import RainbowSwift

final class ForkSwapLiveTests: XCTestCase {
  private let eth = "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE"
  private let usdc = "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48"
  private let dai = "0x6B175474E89094C44Da98b954EedeAC495271d0F"
  private var network: TransferNetwork { TransferNetwork.mainnet }
  private var previousAnvilSetting: Any?
  override func setUp() {
    super.setUp()
    previousAnvilSetting = UserDefaults.standard.object(forKey: "connectedToAnvil")
    UserDefaults.standard.set(true, forKey: "connectedToAnvil")
  }
  override func tearDown() {
    if let previousAnvilSetting { UserDefaults.standard.set(previousAnvilSetting, forKey: "connectedToAnvil") }
    else { UserDefaults.standard.removeObject(forKey: "connectedToAnvil") }
    super.tearDown()
  }

  func testEthToUsdcAndBack() async throws {
    do { _ = try await network.rpc.chainID() }
    catch let error as URLError { throw XCTSkip("anvil fork unavailable: \(error.localizedDescription)") }
    try await withForkSnapshot(network) { try await ethToUsdcAndBack() }
  }

  func testTokenToTokenWithApproval() async throws {
    do { _ = try await network.rpc.chainID() }
    catch let error as URLError { throw XCTSkip("anvil fork unavailable: \(error.localizedDescription)") }
    try await withForkSnapshot(network) { try await tokenToTokenWithApproval() }
  }

  private func ethToUsdcAndBack() async throws {
    try WalletService.shared.importWallet(mnemonic: "test test test test test test test test test test test junk")
    defer { WalletService.shared.clear() }
    let owner = try WalletService.shared.ethereumAddress()
    let before = try await balance(owner)
    let buy = try await quote(owner: owner, sell: eth, buy: usdc, amount: "100000000000000000")
    let first = try await SwapSigner.execute(buy, owner: owner, network: network)
    try await SwapSigner.waitForReceipt(first.hash, rpc: network.rpc)
    let after = try await balance(owner)
    XCTAssertGreaterThan(after, before)
    let sell = try await quote(owner: owner, sell: usdc, buy: eth, amount: AmountFormatting.plainString(after - before))
    let second = try await SwapSigner.execute(sell, owner: owner, network: network)
    try await SwapSigner.waitForReceipt(second.hash, rpc: network.rpc)
    let finalBalance = try await balance(owner)
    XCTAssertLessThan(finalBalance, after)
  }

  private func tokenToTokenWithApproval() async throws {
    try WalletService.shared.importWallet(mnemonic: "test test test test test test test test test test test junk")
    defer { WalletService.shared.clear() }
    let owner = try WalletService.shared.ethereumAddress()
    let initialUSDC = try await balance(owner)
    let fundingQuote = try await quote(owner: owner, sell: eth, buy: usdc, amount: "100000000000000000")
    let fundingHash = try await SwapSigner.execute(fundingQuote, owner: owner, network: network)
    try await SwapSigner.waitForReceipt(fundingHash.hash, rpc: network.rpc)
    let acquired = try await balance(owner) - initialUSDC
    XCTAssertGreaterThan(acquired, 0)
    let swapQuote = try await quote(owner: owner, sell: usdc, buy: dai, amount: AmountFormatting.plainString(acquired))
    let spender = try XCTUnwrap(swapQuote.allowanceTarget)
    let allowanceData = "0xdd62ed3e" + String(repeating: "0", count: 24) + owner.dropFirst(2).lowercased()
      + String(repeating: "0", count: 24) + spender.dropFirst(2).lowercased()
    // On real mainnet this well-known key already approved the router for unlimited USDC; reset it to 0 inside the
    // snapshot (anvil's default accounts are unlocked) so the app's own approve-then-swap path is exercised.
    let revoke = "0x095ea7b3" + String(repeating: "0", count: 24) + spender.dropFirst(2).lowercased() + String(repeating: "0", count: 64)
    let reset = try await forkRPC(network, "eth_sendTransaction", [["from": owner, "to": usdc, "data": revoke]])
    try await SwapSigner.waitForReceipt(try XCTUnwrap(reset as? String), rpc: network.rpc)
    let rawAllowance = try await network.rpc.ethCall(to: usdc, data: allowanceData)
    XCTAssertEqual(try XCTUnwrap(Decimal(hexQuantity: rawAllowance)), 0)
    let daiBefore = try await balance(owner, token: dai)
    let nonceBefore = try await network.rpc.nonce(address: owner)
    let hash = try await SwapSigner.execute(swapQuote, owner: owner, network: network)
    try await SwapSigner.waitForReceipt(hash.hash, rpc: network.rpc)
    let nonceAfter = try await network.rpc.nonce(address: owner)
    let daiAfter = try await balance(owner, token: dai)
    XCTAssertEqual(nonceAfter, nonceBefore + 2)
    XCTAssertGreaterThan(daiAfter, daiBefore)
  }

  private func quote(owner: String, sell: String, buy: String, amount: String) async throws -> SwapQuote {
    try await SwapQuoteClient().quote(SwapQuoteRequest(chainId: 1, toChainId: 1, fromAddress: owner,
      sellTokenAddress: sell, buyTokenAddress: buy, sellAmount: amount, buyAmount: nil, slippage: "500"))
  }

  private func balance(_ owner: String, token: String? = nil) async throws -> Decimal {
    let result = try await network.rpc.ethCall(to: token ?? usdc, data: "0x70a08231" + String(repeating: "0", count: 24) + owner.dropFirst(2).lowercased())
    return try XCTUnwrap(Decimal(hexQuantity: result))
  }
}
