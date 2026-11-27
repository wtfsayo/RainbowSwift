// Port of src/features/ens/data/stores/recordsStore.ts
import Foundation
import XCTest
import WalletCore
@testable import RainbowSwift

final class ENSRecordsTests: XCTestCase {
  private let ensName = "eth"
  private let node = "93cdeb708b7545dc668eb9280176169d1c33cfd8ed6f04690a0bcc88a93fc4ae"
  private func word(_ value: String) -> String { String(repeating: "0", count: 64 - value.count) + value }

  func testNamehash() {
    XCTAssertEqual(EnsResolver.namehash(""), "0x" + String(repeating: "0", count: 64))
    XCTAssertEqual(EnsResolver.namehash(ensName), "0x" + node)
  }

  func testCoinAddressCalldata() throws {
    let address = "0x1234567890123456789012345678901234567890"
    let selector = Hash.keccak256(data: Data("setAddr(bytes32,uint256,bytes)".utf8)).prefix(4).hexString
    for coin in [60, 0x8000000a] {
      let expected = selector + node + word(String(coin, radix: 16)) + word("60") + word("14")
        + String(address.dropFirst(2)) + String(repeating: "0", count: 24)
      XCTAssertEqual(try ENSRecordsService.setAddrCall(name: ensName, coinType: coin, address: address).hexString, expected)
    }
    let vectors: [(Int, UInt8)] = [(0, 0), (2, 48), (3, 30)]
    for (coin, version) in vectors {
      let address = Base58.encode(data: Data([version]) + Data(repeating: 0, count: 20))
      let expected = selector + node + word(String(coin, radix: 16)) + word("60") + word("19")
        + "76a914" + String(repeating: "00", count: 20) + "88ac" + String(repeating: "0", count: 14)
      XCTAssertEqual(try ENSRecordsService.setAddrCall(name: ensName, coinType: coin, address: address).hexString, expected)
    }
    XCTAssertThrowsError(try ENSRecordsService.setAddrCall(name: ensName, coinType: 0, address: "invalid"))
  }


  func testUnknownCoinRetainsRawBytesForClear() throws {
    let value = ENSRecordsService.decodeCoin(999, Data([0xde, 0xad]))
    XCTAssertEqual(value, "0xdead")
    let calls = try ENSRecordsService.clearRecordsCalls(name: ensName, records: ENSRecords(coins: [999: value]))
    XCTAssertEqual(calls, [try ENSRecordsService.setAddrCall(name: ensName, coinType: 999, address: "")])
  }
  func testClearSequence() throws {
    let records = ENSRecords(text: ["url": "example", "avatar": "image"], coins: [60: "0x1234567890123456789012345678901234567890", 999: "some address"], contenthash: Data([1]))
    let calls = try ENSRecordsService.clearRecordsCalls(name: ensName, records: records)
    XCTAssertEqual(calls.count, 5)
    let hash = Data(hexString: node)!
    XCTAssertEqual(calls[0], ENSRegistration.encode("setContenthash(bytes32,bytes)", [.word(hash), .dynamic(Data())]))
    XCTAssertEqual(calls[1], try ENSRecordsService.setAddrCall(name: ensName, coinType: 60, address: ""))
    XCTAssertEqual(calls[2], try ENSRecordsService.setAddrCall(name: ensName, coinType: 999, address: ""))
    XCTAssertEqual(calls[3], ENSRegistration.encode("setText(bytes32,string,string)", [.word(hash), .dynamic(Data("avatar".utf8)), .dynamic(Data())]))
    XCTAssertEqual(calls[4], ENSRegistration.encode("setText(bytes32,string,string)", [.word(hash), .dynamic(Data("url".utf8)), .dynamic(Data())]))
  }
}
