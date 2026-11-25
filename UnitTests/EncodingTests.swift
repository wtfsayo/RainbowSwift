import XCTest
@testable import RainbowSwift

/// Big-endian integer encoding feeds chainID, nonce, gasPrice, gasLimit and amount
/// into the EIP-155 signer; a wrong byte here signs a different transaction.
final class EncodingTests: XCTestCase {
  func testDecimalToBigEndianKnownVectors() {
    XCTAssertEqual(Data.bigEndianInt(11_155_111).hexString, "aa36a7")      // Sepolia chain ID
    XCTAssertEqual(Data.bigEndianInt(21_000).hexString, "5208")            // transfer gas limit
    XCTAssertEqual(Data.bigEndianInt(1).hexString, "01")
    XCTAssertEqual(Data.bigEndianInt(256).hexString, "0100")
    XCTAssertEqual(Data.bigEndianInt(0).hexString, "")                     // RLP zero = empty
    XCTAssertEqual(Data.bigEndianDecimal("1000000000000000000").hexString, "0de0b6b3a7640000") // 1 ETH in wei
    XCTAssertEqual(
      Data.bigEndianDecimal("115792089237316195423570985008687907853269984665640564039457584007913129639935").hexString,
      String(repeating: "f", count: 64)                                    // 2^256 - 1
    )
  }
}
