import XCTest
import WalletCore
@testable import RainbowSwift

// Vectors from hyperliquid-dex/hyperliquid-python-sdk tests/signing_test.py.
final class HyperliquidSigningTests: XCTestCase {
  private func key() throws -> PrivateKey {
    try XCTUnwrap(PrivateKey(data: XCTUnwrap(Data(hexString: "0123456789012345678901234567890123456789012345678901234567890123"))))
  }

  func testCancelMessagePackPreservesFieldOrder() throws {
    let action = HyperliquidValue.map([
      ("type", .string("cancel")),
      ("cancels", .array([.map([("a", .uint(0)), ("o", .uint(12345))])])),
    ])
    XCTAssertEqual(try HyperliquidSigning.messagePack(action).hexString, "82a474797065a663616e63656ca763616e63656c739182a16100a16fcd3039")
  }

  func testProductionPhantomAgentHash() throws {
    let order = HyperliquidValue.map([
      ("a", .uint(4)), ("b", .bool(true)), ("p", .string("1670.1")), ("s", .string("0.0147")),
      ("r", .bool(false)), ("t", .map([("limit", .map([("tif", .string("Ioc"))]))])),
    ])
    let action = HyperliquidValue.map([("type", .string("order")), ("orders", .array([order])), ("grouping", .string("na"))])
    XCTAssertEqual(try HyperliquidSigning.actionHash(action, nonce: 1677777606040).hexString, "0fcbeda5ae3c4950a548021552a4fea2226858c4453571bf3f24ba017eac2908")
  }

  func testL1SignatureMainnetAndTestnet() throws {
    let action = HyperliquidValue.map([("type", .string("dummy")), ("num", .uint(100000000000))])
    let mainnet = try HyperliquidSigning.l1TypedData(action, nonce: 0)
    let testnet = try HyperliquidSigning.l1TypedData(action, nonce: 0, testnet: true)
    let mainnetSignature = try DappMessageSigner.typedData(mainnet, key: key())
    let testnetSignature = try DappMessageSigner.typedData(testnet, key: key())
    XCTAssertEqual(mainnetSignature, "0x053749d5b30552aeb2fca34b530185976545bb22d0b3ce6f62e31be961a59298755c40ba9bf05223521753995abb2f73ab3229be8ec921f350cb447e384d8ed81b")
    XCTAssertEqual(testnetSignature, "0x542af61ef1f429707e3c76c5293c80d01f74ef853e34b76efffcb57e574f951017b8b32f086e8cdede991f1e2c529f5dd5297cbe8128500e00cbaf766204a6131c")
    let wire = try HyperliquidSigning.splitSignature(mainnetSignature)
    XCTAssertEqual(wire["r"] as? String, "0x053749d5b30552aeb2fca34b530185976545bb22d0b3ce6f62e31be961a59298")
    XCTAssertEqual(wire["s"] as? String, "0x755c40ba9bf05223521753995abb2f73ab3229be8ec921f350cb447e384d8ed8")
    XCTAssertEqual(wire["v"] as? UInt8, 27)
  }

  func testWithdrawalSignature() throws {
    let typed = try HyperliquidSigning.userTypedData(primaryType: "HyperliquidTransaction:Withdraw", fields: [("hyperliquidChain", "string"), ("destination", "string"), ("amount", "string"), ("time", "uint64")], message: ["hyperliquidChain": "Testnet", "destination": "0x5e9ee1089755c3435139848e47e6635505d5a13a", "amount": "1", "time": 1687816341423], chainID: 421614)
    let signature = try DappMessageSigner.typedData(typed, key: key())
    XCTAssertEqual(signature, "0x8363524c799e90ce9bc41022f7c39b4e9bdba786e5f9c72b20e43e1462c37cf958b1411a775938b83e29182e8ef74975f9054c8e97ebf5ec2dc8d51bfc8938811c")
    let wire = try HyperliquidSigning.splitSignature(signature)
    XCTAssertEqual(wire["r"] as? String, "0x8363524c799e90ce9bc41022f7c39b4e9bdba786e5f9c72b20e43e1462c37cf9")
    XCTAssertEqual(wire["s"] as? String, "0x58b1411a775938b83e29182e8ef74975f9054c8e97ebf5ec2dc8d51bfc893881")
    XCTAssertEqual(wire["v"] as? UInt8, 28)
  }

  func testSplitSignaturePreservesPaddingAndNormalizesRecovery() throws {
    let r = "00" + String(repeating: "a", count: 62)
    let s = "0" + String(repeating: "b", count: 63)
    for (suffix, expected) in [("00", UInt8(27)), ("01", UInt8(28)), ("1b", UInt8(27)), ("1c", UInt8(28))] {
      let wire = try HyperliquidSigning.splitSignature("0x" + r + s + suffix)
      XCTAssertEqual(wire["r"] as? String, "0x" + r)
      XCTAssertEqual(wire["s"] as? String, "0x" + s)
      XCTAssertEqual(wire["v"] as? UInt8, expected)
    }
    XCTAssertThrowsError(try HyperliquidSigning.splitSignature("0x" + r + s + "02"))
    XCTAssertThrowsError(try HyperliquidSigning.splitSignature("0x" + r))
  }
}
