import XCTest
import WalletCore
@testable import RainbowSwift

final class LedgerAPDUTests: XCTestCase {
  private let path = "m/44'/60'/0'/0/0"

  func testGetAddressCommand() throws {
    XCTAssertEqual(try LedgerAPDU.address(path: path).hexString,
                   "e002000015058000002c8000003c800000000000000000000000")
    XCTAssertThrowsError(try LedgerAPDU.path("m/44'/2147483648"))
  }

  func testMessageCommandsAndChunking() throws {
    let commands = try LedgerAPDU.chunks(path: path, payload: Data(repeating: 0xaa, count: 130), instruction: 0x08)
    XCTAssertEqual(commands.count, 2)
    XCTAssertEqual(commands[0].prefix(30).hexString, "e008000096058000002c8000003c80000000000000000000000000000082")
    XCTAssertEqual(commands[1].prefix(5).hexString, "e008800005")
  }

  func testTypedMessageCommand() throws {
    let command = try LedgerAPDU.typedMessage(path: path, domain: Data(repeating: 1, count: 32), message: Data(repeating: 2, count: 32))
    XCTAssertEqual(command.prefix(5).hexString, "e00c000055")
    XCTAssertEqual(command.suffix(64), Data(repeating: 1, count: 32) + Data(repeating: 2, count: 32))
    XCTAssertThrowsError(try LedgerAPDU.typedMessage(path: path, domain: Data(), message: Data(repeating: 2, count: 32)))
  }

  func testBLEFramesAndResponse() throws {
    let apdu = try XCTUnwrap(Data(hexString: "e002000015058000002c8000003c800000000000000000000000"))
    let frames = try LedgerAPDU.frames(apdu, mtu: 20)
    XCTAssertEqual(frames[0].hexString, "050000001ae002000015058000002c8000003c80")
    XCTAssertEqual(frames[1], Data([5, 0, 1]) + Data(repeating: 0, count: 11))
    var receiver = LedgerAPDU.Receiver()
    XCTAssertNil(try receiver.receive(Data([5, 0, 0, 0, 4, 0x12])))
    let complete = try XCTUnwrap(receiver.receive(Data([5, 0, 1, 0x34, 0x90, 0])))
    XCTAssertEqual(try LedgerAPDU.response(complete), Data([0x12, 0x34]))
    XCTAssertThrowsError(try LedgerAPDU.response(Data([0x69, 0x85])))
    var invalid = LedgerAPDU.Receiver()
    XCTAssertThrowsError(try invalid.receive(Data([5, 0, 1, 0, 0])))
  }

  func testTypedDataHashesMatchWalletCoreDigest() throws {
    let json = """
    {"types":{"EIP712Domain":[{"name":"name","type":"string"},{"name":"chainId","type":"uint256"}],"Mail":[{"name":"contents","type":"string"},{"name":"recipient","type":"address"}]},"primaryType":"Mail","domain":{"name":"Rainbow","chainId":1},"message":{"contents":"Hello","recipient":"0x1111111111111111111111111111111111111111"}}
    """
    let (domain, message) = try LedgerTypedData.hashes(json)
    XCTAssertEqual(Hash.keccak256(data: Data([0x19, 1]) + domain + message), EthereumAbi.encodeTyped(messageJson: json))
  }

  func testResolutionFailureFallsBack() async {
    let resolution = await LedgerResolution.attempt { throw LedgerError.invalidData }
    XCTAssertNil(resolution)
  }

  func testResolutionTimeoutFallsBack() async {
    let resolution = await LedgerResolution.attempt(timeout: 10_000_000) {
      try await Task.sleep(nanoseconds: 100_000_000)
      return LedgerResolution()
    }
    XCTAssertNil(resolution)
  }

  func testTransactionSerializationFixtures() throws {
    let legacy = try TransferSigner.nativeInput(to: "0x3535353535353535353535353535353535353535",
      amountUnits: "1000000000000000000", gasPriceWei: "20000000000", gasLimit: 21000, nonce: 9, chainId: 1)
    XCTAssertEqual(try LedgerTransaction(legacy).encoding.payload.hexString,
      "ec098504a817c800825208943535353535353535353535353535353535353535880de0b6b3a764000080018080")
    let typed = try TransferSigner.nativeInput(to: "0x1111111111111111111111111111111111111111",
      amountUnits: "0", fee: .eip1559(maxFee: "2", priorityFee: "1"), gasLimit: 21000, nonce: 0, chainId: 1)
    XCTAssertEqual(try LedgerTransaction(typed).encoding.payload.hexString,
      "02df018001028252089411111111111111111111111111111111111111118080c0")
  }

  func testResponseParsingAndStatusFailures() throws {
    let address = "0123456789abcdef0123456789abcdef01234567"
    let response = Data([2, 0x04, 0x02, 40]) + Data(address.utf8)
    XCTAssertEqual(try LedgerAPDU.parseAddress(response), "0x" + address)
    XCTAssertThrowsError(try LedgerAPDU.parseAddress(Data([65, 4])))
    XCTAssertThrowsError(try LedgerAPDU.response(Data([0x6a, 0x80]))) { error in
      guard let error = error as? LedgerError, case .status(0x6a80) = error else { return XCTFail("wrong status") }
    }
    XCTAssertThrowsError(try LedgerAPDU.signature(Data(repeating: 0, count: 64)))
    var receiver = LedgerAPDU.Receiver()
    XCTAssertThrowsError(try receiver.receive(Data([5, 0, 0, 0, 1, 1, 2])))
  }

}
