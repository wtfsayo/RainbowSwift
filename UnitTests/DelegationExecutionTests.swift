import XCTest
import WalletCore
@testable import RainbowSwift

final class DelegationExecutionTests: XCTestCase {
  private let owner = "0x" + String(repeating: "11", count: 20)
  private func word(_ hex: String) -> String { String(repeating: "0", count: 64 - hex.count) + hex }
  private func hash(_ hex: String) throws -> String { "0x" + Hash.keccak256(data: try XCTUnwrap(Data(hexString: hex))).hexString }

  func testSDKCallAndPrepareIntentABIPreimages() throws {
    let call = RelayCall(to: owner, value: "7", data: "0xabcd")
    let array = word("1") + word("20") + word(String(owner.dropFirst(2))) + word("7") + word("60") + word("2") + "abcd" + String(repeating: "0", count: 60)
    XCTAssertEqual(try RelayCallHash.calls([call]), try hash(word("20") + array))
    XCTAssertEqual(try RelayCallHash.prepareIntent([call], value: "7"), try hash(word("1") + word("0") + word("7") + word("80") + array))
    let selector = Hash.keccak256(data: Data("execute(((address,uint256,bytes)[],bool))".utf8)).prefix(4).hexString
    XCTAssertEqual(try RelayCallHash.executeCalldata([call]).hexString, selector + word("20") + word("40") + word("1") + array)
  }

  func testSDKChainSetDomainWithSortedDistinctIDs() throws {
    let domain = Data("rainbow-relay:chain-set:v1".utf8).hexString + String(repeating: "0", count: 12)
    let abi = word("40") + word("80") + word("1a") + domain + word("2") + word("1") + word("2105")
    XCTAssertEqual(try RelayChainSetHash.hash([8453, 1, 8453]), try hash(abi))
  }

  func testFeeHashDynamicTupleOffsetsAndSubsidyRounding() throws {
    func stringTail(_ value: String) -> String {
      let bytes = Data(value.utf8)
      return word(String(bytes.count, radix: 16)) + bytes.hexString + String(repeating: "0", count: (32 - bytes.count) * 2)
    }
    let fee = RelayFeeDerivation(version: "1", kind: "BACKEND_ESTIMATE", sourceId: "x", policyVersion: "1", components: [],
      subsidizedAmount: "0", adjustmentBps: 0, adjustmentKind: "BUFFER", roundingMode: "FLOOR")
    let header = ["20", "1", "120", "160", "1", "1a0", "0", "0", "1c0", "200"].map(word).joined()
    let digest = try hash(header + stringTail("BACKEND_ESTIMATE") + stringTail("x") + word("0") + stringTail("BUFFER") + stringTail("FLOOR"))
    XCTAssertEqual(try fee.hash(), digest)
    XCTAssertNoThrow(try fee.validate(expectedHash: digest, expectedMaxFee: "0"))
    let fraction = RelayFeeDerivation(version: "1", kind: fee.kind, sourceId: fee.sourceId, policyVersion: "1",
      components: [.init(code: "gas", amount: "102")], subsidizedAmount: "1", adjustmentBps: 99,
      adjustmentKind: fee.adjustmentKind, roundingMode: "CEIL")
    let fractionHeader = ["20", "1", "120", "160", "1", "1a0", "1", "63", "260", "2a0"].map(word).joined()
    let component = word("1") + word("20") + word("40") + word("66") + stringTail("gas")
    let fractionDigest = try hash(fractionHeader + stringTail("BACKEND_ESTIMATE") + stringTail("x") + component + stringTail("BUFFER") + stringTail("CEIL"))
    // (102 - 1) * 99 / 10000 = 0.9999, rounded up to one additional unit.
    XCTAssertNoThrow(try fraction.validate(expectedHash: fractionDigest, expectedMaxFee: "102", maxAdjustmentBps: 100))
    XCTAssertThrowsError(try fraction.validate(expectedHash: fractionDigest, expectedMaxFee: "101"))
  }

  func testBatchValueUsesAll256Bits() throws {
    let large = RelayCall(to: owner, value: "0xffffffffffffffff", data: "0x")
    let one = RelayCall(to: owner, value: "0001", data: "0x")
    let batch = try RelayCallHash.batch([large, one])
    XCTAssertEqual(batch.value, "18446744073709551616")
    XCTAssertEqual(batch.calls[1].value, "0x1")
    let maxValue = RelayCall(to: owner, value: "0x" + String(repeating: "f", count: 64), data: "0x")
    XCTAssertThrowsError(try RelayCallHash.batch([maxValue, one]))
    XCTAssertThrowsError(try RelayCallHash.batch([]))
    XCTAssertThrowsError(try RelayCallHash.batch([RelayCall(to: owner, value: "1", data: "0x0x01")]))
  }

  func testExecutionDecisionResolvesBackendAndOnchainConflict() {
    let target = DelegationProtocol.implementation
    func status(_ kind: String, hint: String? = nil, reason: String? = "UPDATE_REASON_RAINBOW_ONBOARDING") -> DelegationStatus {
      .init(delegationStatus: "DELEGATION_STATUS_" + kind, current: nil, revoke: nil,
        updates: .init(reason: reason, latest: hint.map { .init(address: $0, name: nil) }))
    }
    func decide(_ status: DelegationStatus, chain: Int = 1, code: String?) -> UInt8? {
      DelegationExecutionService.authority(status: status, chainId: chain, onchain: code)?.code
    }
    XCTAssertEqual(decide(status("NOT_DELEGATED"), code: nil), 2)
    XCTAssertEqual(decide(status("NOT_DELEGATED"), code: target), 1)
    XCTAssertEqual(decide(status("THIRD_PARTY_DELEGATED"), code: target), 2)
    XCTAssertEqual(decide(status("RAINBOW_DELEGATED"), code: target), 1)
    XCTAssertNil(decide(status("RAINBOW_DELEGATED"), code: nil))
    XCTAssertNil(decide(status("RAINBOW_DELEGATED"), code: owner))
    XCTAssertNil(decide(status("NOT_DELEGATED", hint: owner), code: nil))
    XCTAssertNil(decide(status("NOT_DELEGATED", reason: nil), code: nil))
    XCTAssertNil(decide(status("NOT_DELEGATED"), chain: 11155111, code: nil))
  }

  func testRevokeEIP7702UnsignedFieldEncoding() throws {
    let zero = DelegationTransaction.zeroAddress
    let auth = DelegationSigner.Authorization(address: zero, chainId: 1, nonce: 1, yParity: 0, r: "0x" + word("1"), s: "0x" + word("2"))
    let transaction = DelegationTransaction(account: owner, chainId: 1, nonce: 0, gas: 96_000, priorityFee: "1", maxFee: "2",
      value: "0", data: Data(), authorization: auth)
    let preimage = "04f83c018001028301770094" + owner.dropFirst(2) + "8080c0dbda0194" + zero.dropFirst(2) + "01800102"
    XCTAssertEqual((Data([4]) + DelegationTransaction.list(try transaction.fields())).hexString, preimage)
    let wrongNonce = DelegationTransaction(account: owner, chainId: 1, nonce: 1, gas: 96_000, priorityFee: "1", maxFee: "2",
      value: "0", data: Data(), authorization: auth)
    XCTAssertThrowsError(try wrongNonce.fields())
  }

  func testManagedExecutionExtractsOnchainHashesAndTerminalFailure() throws {
    let snapshot: [String: Any] = ["status": "CONFIRMED", "updatedAtMs": 2, "onchain": ["type": "crosschain",
      "origin": ["chainId": 1, "txHashes": ["0xaa", "0xbb"]], "destination": ["chainId": 137, "txHashes": ["0xcc"]]]]
    let status = try ManagedExecutionStatus(executionId: "id", update: ["status": snapshot])
    XCTAssertEqual(status.originHash, "0xaa")
    XCTAssertEqual(status.destinationHashes, ["0xcc"])
    XCTAssertNil(status.failureMessage)
    let failure = try ManagedExecutionStatus(executionId: "id", update: ["status": ["status": "REVERTED", "updatedAtMs": 3,
      "errorCode": "EXECUTION_REVERTED", "errorMessage": "Allowance exceeded"]])
    XCTAssertEqual(failure.failureMessage, "Managed relay execution reverted: Allowance exceeded")
    XCTAssertThrowsError(try ManagedExecutionStatus(executionId: "id", update: ["status": ["status": "CONFIRMED"]]))
  }
}
