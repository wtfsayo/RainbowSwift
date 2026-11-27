import XCTest
@testable import RainbowSwift

final class PendingTransactionsTests: XCTestCase {
  private func pending(hash: String = "0xabc", from: String = "0xSender", nonce: Int? = 4, chain: Int = 1) -> PendingSend {
    PendingSend(hash: hash, from: from, to: "0xRecipient", contract: nil, amountUnits: "1",
                gasLimit: 21000, nonce: nonce, chainID: chain, symbol: "ETH", assetName: "Ethereum",
                iconURL: nil, decimals: 18, createdAt: Date(timeIntervalSince1970: 1), action: "send",
                maxFee: "2", priorityFee: "1")
  }

  private func transaction(hash: String = "0xother", from: String = "0xsender", nonce: Int = 4, chain: Int = 1) throws -> PlatformTransaction {
    let json: [String: Any] = ["id": hash, "type": "transaction", "chainId": chain, "status": "confirmed",
                               "hash": hash, "addressFrom": from, "nonce": nonce]
    return try JSONDecoder().decode(PlatformTransaction.self, from: JSONSerialization.data(withJSONObject: json))
  }

  func testMatchingHashDropsLocalRowCaseInsensitively() throws {
    let item = pending()
    let match = try transaction(hash: "0xABC", from: "0xdifferent", nonce: 9)
    XCTAssertTrue(PendingTransactionMerge.unresolved([item], platform: [match], receiptIDs: []).isEmpty)
  }

  func testSameSenderAndNonceWithDifferentHashDoesNotSupersede() throws {
    let item = pending()
    let superseding = try transaction()
    XCTAssertEqual(PendingTransactionMerge.unresolved([item], platform: [superseding], receiptIDs: []).map(\.id), [item.id])
    let otherChain = try transaction(chain: 10)
    let otherSender = try transaction(from: "0xsomeoneElse")
    let otherNonce = try transaction(nonce: 5)
    XCTAssertEqual(PendingTransactionMerge.unresolved([item], platform: [otherChain, otherSender, otherNonce], receiptIDs: []).map(\.id), [item.id])
  }

  func testReceiptDropsOnlyItsPendingRecord() {
    let mined = pending()
    let unmined = pending(hash: "0xdef", nonce: 5)
    XCTAssertEqual(PendingTransactionMerge.unresolved([mined, unmined], platform: [], receiptIDs: [mined.id]).map(\.id), [unmined.id])
  }

  func testManagedExecutionsUseRelayIdentityRatherThanWalletNonce() throws {
    var first = pending(hash: "execution-1", nonce: nil)
    first.relayExecutionID = "execution-1"
    var second = pending(hash: "execution-2", nonce: nil)
    second.relayExecutionID = "execution-2"
    XCTAssertFalse(first.hasSamePendingIdentity(as: second))
    var updated = first
    updated.hash = "0xorigin"
    XCTAssertTrue(first.hasSamePendingIdentity(as: updated))
    let unrelated = try transaction(nonce: -1)
    XCTAssertEqual(PendingTransactionMerge.unresolved([first], platform: [unrelated], receiptIDs: []).map(\.id), [first.id])
  }
}
