import Foundation
import XCTest
@testable import RainbowSwift

final class SepoliaSendLiveTests: XCTestCase {
  override func setUpWithError() throws {
    try WalletService.shared.createWallet()
  }

  override func tearDown() {
    WalletService.shared.clear()
  }

  func testUnfundedNativeTransferIsRejectedForInsufficientFunds() async throws {
    let rpc = EthereumRPC.sepolia
    let address = try WalletService.shared.ethereumAddress()
    let gasPrice: Decimal
    let nonce: Int
    let chainId: Int
    do {
      gasPrice = try await rpc.gasPrice()
      nonce = try await rpc.nonce(address: address)
      chainId = try await rpc.chainID()
    } catch let error as URLError {
      throw XCTSkip("Sepolia RPC unreachable: \(error.localizedDescription)")
    }

    XCTAssertEqual(chainId, 11155111)
    guard chainId == 11155111 else { return }

    let input = try TransferSigner.nativeInput(
      to: "0x000000000000000000000000000000000000dEaD",
      amountUnits: "1",
      gasPriceWei: AmountFormatting.plainString(gasPrice),
      gasLimit: 21000,
      nonce: nonce,
      chainId: chainId
    )
    let signedHex = try await WalletService.shared.sign(input)

    do {
      _ = try await rpc.sendRawTransaction(signedHex: signedHex)
      XCTFail("Unfunded transaction was accepted")
    } catch let error as URLError {
      throw XCTSkip("Sepolia RPC unreachable: \(error.localizedDescription)")
    } catch RPCError.node(let message) {
      XCTAssertTrue(message.localizedCaseInsensitiveContains("insufficient funds"), "Unexpected node rejection: \(message)")
    } catch {
      XCTFail("Expected an insufficient funds node error, got: \(error)")
    }
  }
}
