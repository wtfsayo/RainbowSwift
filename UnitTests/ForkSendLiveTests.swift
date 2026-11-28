import Foundation
import WalletCore
import XCTest
@testable import RainbowSwift

/// Mainnet-shaped sends against a local anvil fork (`scripts/anvil-fork.sh`), using anvil's funded default account.
/// Skips when no fork is listening on 127.0.0.1:8545.
final class ForkSendLiveTests: XCTestCase {
  private static let anvilMnemonic = "test test test test test test test test test test test junk"
  private static let weth = "0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2"
  private static let recipient = "0x000000000000000000000000000000000000dEaD"
  private var network: TransferNetwork { TransferNetwork.mainnet }
  private var previousAnvilSetting: Any?

  override func setUpWithError() throws {
    previousAnvilSetting = UserDefaults.standard.object(forKey: "connectedToAnvil")
    UserDefaults.standard.set(true, forKey: "connectedToAnvil")
    try WalletService.shared.importWallet(mnemonic: Self.anvilMnemonic)
  }

  override func tearDown() {
    if let previousAnvilSetting {
      UserDefaults.standard.set(previousAnvilSetting, forKey: "connectedToAnvil")
    } else {
      UserDefaults.standard.removeObject(forKey: "connectedToAnvil")
    }
    WalletService.shared.clear()
  }

  func testNativeAndERC20TransfersSettleOnFork() async throws {
    let rpc = network.rpc
    let from = try WalletService.shared.ethereumAddress()
    do {
      let chainId = try await rpc.chainID()
      XCTAssertEqual(chainId, network.chainID)
    } catch let error as URLError {
      throw XCTSkip("anvil fork not running: \(error.localizedDescription)")
    }

    // 1 ETH native transfer.
    let oneEth = "1000000000000000000"
    let before = try await rpc.balance(address: Self.recipient)
    try await send(native: oneEth, to: Self.recipient, from: from)
    let after = try await rpc.balance(address: Self.recipient)
    XCTAssertEqual(after - before, Decimal(string: oneEth)!)

    // Wrap 1 ETH (WETH deposit fallback), then transfer 0.25 WETH with an ERC-20 transfer.
    try await send(native: oneEth, to: Self.weth, from: from)
    let quarter = "250000000000000000"
    let wethBefore = try await wethBalance(Self.recipient)
    let data = try TransferSigner.erc20TransferData(to: Self.recipient, amountUnits: quarter)
    let gas = try await rpc.estimateGas(from: from, to: Self.weth, value: nil, data: data)
    let input = try TransferSigner.tokenInput(contract: Self.weth, to: Self.recipient, amountUnits: quarter,
                                              fee: try await fee(), gasLimit: limit(gas),
                                              nonce: try await rpc.nonce(address: from), chainId: network.chainID)
    try await broadcast(input)
    let wethAfter = try await wethBalance(Self.recipient)
    XCTAssertEqual(wethAfter - wethBefore, Decimal(string: quarter)!)
  }

  private func send(native amount: String, to: String, from: String) async throws {
    let rpc = network.rpc
    let gas = try await rpc.estimateGas(from: from, to: to, value: Decimal(string: amount), data: nil)
    let input = try TransferSigner.nativeInput(to: to, amountUnits: amount, fee: try await fee(), gasLimit: limit(gas),
                                               nonce: try await rpc.nonce(address: from), chainId: network.chainID)
    try await broadcast(input)
  }

  /// anvil can answer reads before an automined block lands, so wait for the receipt before reading state.
  private func broadcast(_ input: EthereumSigningInput) async throws {
    let rpc = network.rpc
    let hash = try await rpc.sendRawTransaction(signedHex: WalletService.shared.sign(input))
    for _ in 0..<50 {
      if let receipt = try await rpc.transactionReceipt(hash: hash) {
        XCTAssertTrue(receipt.status, "transaction \(hash) reverted")
        return
      }
      try await Task.sleep(for: .milliseconds(100))
    }
    XCTFail("transaction \(hash) not mined")
  }

  /// Type-2 fee: priority at the median percentile, max fee = 2 × base fee + priority.
  private func fee() async throws -> TransferSigner.Fee {
    let history = try await network.rpc.transferFeeHistory()
    let priority = history.priorities[1]
    return .eip1559(maxFee: AmountFormatting.plainString(history.baseFee * 2 + priority),
                    priorityFee: AmountFormatting.plainString(priority))
  }

  private func limit(_ estimate: Decimal) -> Int { NSDecimalNumber(decimal: estimate).intValue * 11 / 10 }

  private func wethBalance(_ owner: String) async throws -> Decimal {
    let call = "0x70a08231" + String(repeating: "0", count: 24) + owner.dropFirst(2).lowercased()
    let result = try await network.rpc.ethCall(to: Self.weth, data: call)
    return try XCTUnwrap(Decimal(hexQuantity: result))
  }
}
