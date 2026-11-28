import XCTest
@testable import RainbowSwift

final class TransferSigningTests: XCTestCase {
  private let recipient = "0x1111111111111111111111111111111111111111"
  private let contract = "0x2222222222222222222222222222222222222222"

  override func setUpWithError() throws {
    try WalletService.shared.importPrivateKey(hex: "4c0883a69102937d6231471b5dbb6204fe5129617082792ae468d01a3f362318")
  }
  override func tearDown() { WalletService.shared.clear() }

  func testNativeLegacyTransaction() async throws {
    let input = try TransferSigner.nativeInput(to: recipient, amountUnits: "1000000000000000000", gasPriceWei: "20000000000", gasLimit: 21000, nonce: 7, chainId: 11155111)
    let fields = try await decode(WalletService.shared.sign(input))
    XCTAssertEqual(fields.count, 9)
    XCTAssertEqual(fields[0], Data.bigEndianInt(7))
    XCTAssertEqual(fields[1], Data.bigEndianDecimal("20000000000"))
    XCTAssertEqual(fields[2], Data.bigEndianInt(21000))
    XCTAssertEqual(fields[3].hexString, String(recipient.dropFirst(2)))
    XCTAssertEqual(fields[4], Data.bigEndianDecimal("1000000000000000000"))
    XCTAssertTrue(fields[5].isEmpty)
    XCTAssertEqual((integer(fields[6]) - 35) / 2, 11155111)
    XCTAssertTrue([35, 36].contains(integer(fields[6]) - 11155111 * 2))
  }

  func testERC20LegacyTransactionAndABI() async throws {
    let vector = "a9059cbb" + String(repeating: "0", count: 24) + String(repeating: "1", count: 40) + String(repeating: "0", count: 62) + "2a"
    XCTAssertEqual(try TransferSigner.erc20TransferData(to: recipient, amountUnits: "42").hexString, vector)
    let input = try TransferSigner.tokenInput(contract: contract, to: recipient, amountUnits: "42", gasPriceWei: "3000000000", gasLimit: 65000, nonce: 2, chainId: 11155111)
    let fields = try await decode(WalletService.shared.sign(input))
    XCTAssertEqual(fields.count, 9)
    XCTAssertEqual(fields[0], Data.bigEndianInt(2))
    XCTAssertEqual(fields[1], Data.bigEndianDecimal("3000000000"))
    XCTAssertEqual(fields[2], Data.bigEndianInt(65000))
    XCTAssertEqual(fields[3].hexString, String(contract.dropFirst(2)))
    XCTAssertTrue(fields[4].isEmpty)
    XCTAssertEqual(fields[5].hexString, vector)
    XCTAssertEqual((integer(fields[6]) - 35) / 2, 11155111)
    XCTAssertTrue([35, 36].contains(integer(fields[6]) - 11155111 * 2))
  }

  func testNativeEIP1559Transaction() async throws {
    let input = try TransferSigner.nativeInput(to: recipient, amountUnits: "1000000000000000000",
      fee: .eip1559(maxFee: "20000000000", priorityFee: "2000000000"), gasLimit: 21000, nonce: 7, chainId: 11155111)
    let signed = try await WalletService.shared.sign(input)
    XCTAssertTrue(signed.hasPrefix("02"))
    let fields = try decode(String(signed.dropFirst(2)))
    XCTAssertEqual(fields.count, 12)
    XCTAssertEqual(fields[0], Data.bigEndianInt(11155111))
    XCTAssertEqual(fields[1], Data.bigEndianInt(7))
    XCTAssertEqual(fields[2], Data.bigEndianDecimal("2000000000"))
    XCTAssertEqual(fields[3], Data.bigEndianDecimal("20000000000"))
    XCTAssertEqual(fields[4], Data.bigEndianInt(21000))
    XCTAssertEqual(fields[5].hexString, String(recipient.dropFirst(2)))
    XCTAssertEqual(fields[6], Data.bigEndianDecimal("1000000000000000000"))
    XCTAssertTrue(fields[7].isEmpty)
    XCTAssertTrue(fields[8].isEmpty)
  }

  func testERC20EIP1559Transaction() async throws {
    let input = try TransferSigner.tokenInput(contract: contract, to: recipient, amountUnits: "42",
      fee: .eip1559(maxFee: "3000000000", priorityFee: "1000000000"), gasLimit: 65000, nonce: 2, chainId: 11155111)
    let signed = try await WalletService.shared.sign(input)
    XCTAssertTrue(signed.hasPrefix("02"))
    let fields = try decode(String(signed.dropFirst(2)))
    XCTAssertEqual(fields.count, 12)
    XCTAssertEqual(fields[0], Data.bigEndianInt(11155111))
    XCTAssertEqual(fields[1], Data.bigEndianInt(2))
    XCTAssertEqual(fields[2], Data.bigEndianDecimal("1000000000"))
    XCTAssertEqual(fields[3], Data.bigEndianDecimal("3000000000"))
    XCTAssertEqual(fields[4], Data.bigEndianInt(65000))
    XCTAssertEqual(fields[5].hexString, String(contract.dropFirst(2)))
    XCTAssertTrue(fields[6].isEmpty)
    XCTAssertEqual(fields[7], try TransferSigner.erc20TransferData(to: recipient, amountUnits: "42"))
    XCTAssertTrue(fields[8].isEmpty)
  }

  private func integer(_ bytes: Data) -> Int { bytes.reduce(0) { $0 * 256 + Int($1) } }

  private func decode(_ hex: String) throws -> [Data] {
    let bytes = [UInt8](try XCTUnwrap(Data(hexString: hex)))
    var index = 0
    func length(_ count: Int) throws -> Int {
      guard count > 0, index + count <= bytes.count else { throw DecodeError.invalid }
      var result = 0
      for _ in 0..<count { result = result * 256 + Int(bytes[index]); index += 1 }
      return result
    }
    guard !bytes.isEmpty else { throw DecodeError.invalid }
    let prefix = bytes[index]; index += 1
    let listLength: Int
    if prefix >= 0xf8 { listLength = try length(Int(prefix - 0xf7)) }
    else if prefix >= 0xc0 { listLength = Int(prefix - 0xc0) }
    else { throw DecodeError.invalid }
    guard index + listLength == bytes.count else { throw DecodeError.invalid }
    var result: [Data] = []
    while index < bytes.count {
      let first = bytes[index]; index += 1
      if first < 0x80 { result.append(Data([first])); continue }
      if first == 0xc0 { result.append(Data()); continue }
      guard first < 0xc0 else { throw DecodeError.invalid }
      let count = first <= 0xb7 ? Int(first - 0x80) : try length(Int(first - 0xb7))
      guard index + count <= bytes.count else { throw DecodeError.invalid }
      result.append(Data(bytes[index..<(index + count)])); index += count
    }
    return result
  }
  private enum DecodeError: Error { case invalid }
}
