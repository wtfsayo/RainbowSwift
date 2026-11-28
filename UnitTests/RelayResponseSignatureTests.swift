// Port of @rainbow-me/sdk dist/index.js:8681-8753 (src/relay/responseDigest.ts).
import XCTest
import WalletCore
@testable import RainbowSwift

final class RelayResponseSignatureTests: XCTestCase {
  func testTypedResponseAndSignerPin() throws {
    let one = "0x" + String(repeating: "11", count: 32)
    let two = "0x" + String(repeating: "22", count: 32)
    let three = "0x" + String(repeating: "33", count: 32)
    let four = "0x" + String(repeating: "44", count: 32)
    let five = "0x" + String(repeating: "55", count: 32)
    let binding = RelayResponseBinding(quoteDigest: one, executionDigest: two, callsHash: three,
                                       providerContinuationHash: four, walletCursor: 1, clientRequestId: five)
    let key = try XCTUnwrap(PrivateKey(data: Data(repeating: 0, count: 31) + Data([1])))
    let typedData: [String: Any] = [
      "types": ["EIP712Domain": [["name": "name", "type": "string"], ["name": "version", "type": "string"]],
                "PrepareResponseBinding": [["name": "quoteDigest", "type": "bytes32"], ["name": "executionDigest", "type": "bytes32"],
                  ["name": "callsHash", "type": "bytes32"], ["name": "providerContinuationHash", "type": "bytes32"],
                  ["name": "walletCursor", "type": "uint32"], ["name": "clientRequestId", "type": "bytes32"]]],
      "primaryType": "PrepareResponseBinding", "domain": ["name": "RainbowRelayPrepare", "version": "1"],
      "message": ["quoteDigest": one, "executionDigest": two, "callsHash": three,
                  "providerContinuationHash": four, "walletCursor": 1, "clientRequestId": five]
    ]
    let json = try XCTUnwrap(String(data: JSONSerialization.data(withJSONObject: typedData), encoding: .utf8))
    let raw = EthereumMessageSigner.signTypedMessage(privateKey: key, messageJson: json)
    let signature = raw.hasPrefix("0x") ? raw : "0x" + raw
    let signer = "0x7e5f4552091a69125d5dfcb7b8c2659029395bdf"
    XCTAssertTrue(try RelayResponseSignature.verify(binding, signature: signature, signer: signer))
    XCTAssertFalse(try RelayResponseSignature.verify(binding, signature: signature, signer: "0x0000000000000000000000000000000000000000"))
    let changed = RelayResponseBinding(quoteDigest: one, executionDigest: two, callsHash: three,
                                       providerContinuationHash: four, walletCursor: 2, clientRequestId: five)
    XCTAssertFalse(try RelayResponseSignature.verify(changed, signature: signature, signer: signer))
    XCTAssertThrowsError(try RelayResponseSignature.verify(binding, signature: signature, signer: ""))
  }

  func testRelayPreflightRejectsSignerMismatchAndExpiredQuote() throws {
    let hash = "0x" + String(repeating: "11", count: 32)
    let binding = RelayResponseBinding(quoteDigest: hash, executionDigest: hash, callsHash: hash,
                                       providerContinuationHash: hash, walletCursor: 0, clientRequestId: hash)
    let signer = "0x7e5f4552091a69125d5dfcb7b8c2659029395bdf"
    let key = try XCTUnwrap(PrivateKey(data: Data(repeating: 0, count: 31) + Data([1])))
    let signature = "0x" + (try XCTUnwrap(key.sign(digest: RelayResponseSignature.digest(binding), curve: .secp256k1))).hexString
    XCTAssertNoThrow(try RelayPreparedBinding.validate(response: binding, expected: binding, signature: signature,
      responseSigner: signer, expectedSigner: signer, responseChainSetHash: hash, expectedChainSetHash: hash,
      payer: "sponsor", expectedPayer: "sponsor", issuedAt: 100, expiresAt: 160,
      maxClockSkewSec: 0, now: 120, walletProgramCount: 0))
    XCTAssertThrowsError(try RelayPreparedBinding.validate(response: binding, expected: binding, signature: signature,
      responseSigner: signer, expectedSigner: "0x0000000000000000000000000000000000000000",
      responseChainSetHash: hash, expectedChainSetHash: hash, payer: "sponsor", expectedPayer: "sponsor",
      issuedAt: 100, expiresAt: 160, maxClockSkewSec: 0, now: 120, walletProgramCount: 0)) { error in
        guard let failure = error as? RelayPreparedBinding.Failure, case .signerMismatch = failure else { return XCTFail("Unexpected error: \(error)") }
      }
    XCTAssertThrowsError(try RelayPreparedBinding.validate(response: binding, expected: binding, signature: signature,
      responseSigner: signer, expectedSigner: signer, responseChainSetHash: hash, expectedChainSetHash: hash,
      payer: "sponsor", expectedPayer: "sponsor", issuedAt: 100, expiresAt: 160,
      maxClockSkewSec: 0, now: 156, walletProgramCount: 0)) { error in
        guard let failure = error as? RelayPreparedBinding.Failure, case .invalidTime = failure else { return XCTFail("Unexpected error: \(error)") }
      }
  }

  func testChainSetHashNormalizesAndRejectsInvalidIDs() throws {
    XCTAssertEqual(try RelayChainSetHash.hash([8453, 1, 8453]), try RelayChainSetHash.hash([1, 8453]))
    XCTAssertNotEqual(try RelayChainSetHash.hash([1]), try RelayChainSetHash.hash([8453]))
    XCTAssertThrowsError(try RelayChainSetHash.hash([]))
    XCTAssertThrowsError(try RelayChainSetHash.hash([0]))
  }

  func testCallCommitmentsNormalizeNumericEncodingAndBindOrder() throws {
    let a = RelayCall(to: "0x1111111111111111111111111111111111111111", value: "10", data: "0x")
    let b = RelayCall(to: "0x2222222222222222222222222222222222222222", value: "0", data: "0x1234")
    let hexadecimal = RelayCall(to: a.to, value: "0x0a", data: a.data)
    XCTAssertEqual(try RelayCallHash.calls([a]), try RelayCallHash.calls([hexadecimal]))
    XCTAssertNotEqual(try RelayCallHash.calls([a, b]), try RelayCallHash.calls([b, a]))
    XCTAssertNotEqual(try RelayCallHash.prepareIntent([a], value: "10"), try RelayCallHash.prepareIntent([a], value: "11"))
  }

  func testQuoteDigestBindsSignerAndTerms() throws {
    let zero = "0x" + String(repeating: "00", count: 32)
    let signer = "0x7e5f4552091a69125d5dfcb7b8c2659029395bdf"
    let nullAddress = "0x0000000000000000000000000000000000000000"
    let bindings = RelayIntentBindings(prepareIntentHash: zero, callsHash: zero, policyBindingHash: zero,
                                       runtimeBindingHash: zero, authorityCode: 0, authorityAddress: nullAddress)
    let terms = RelayQuoteTerms(quoteId: zero, issuedAt: 100, expiresAt: 160, maxClockSkewSec: 5, payer: "sponsor",
                                feeChainId: 1, feeToken: nil, maxFee: "0", feeDerivationHash: zero)
    let domain = RelayQuoteDomain(relayId: "rainbow", relayVersion: "1", environment: "production",
                                  chainSetHash: zero, quoteSigner: signer)
    let other = RelayQuoteDomain(relayId: "rainbow", relayVersion: "1", environment: "production",
                                 chainSetHash: zero, quoteSigner: nullAddress)
    XCTAssertNotEqual(try RelayQuoteDigest.hash(domain: domain, bindings: bindings, terms: terms),
                      try RelayQuoteDigest.hash(domain: other, bindings: bindings, terms: terms))
  }

  func testDelegatedProgramUsesCaliburRootAuthority() throws {
    let owner = "0x7e5f4552091a69125d5dfcb7b8c2659029395bdf"
    let implementation = "0x612373d7003d694220f7800eeaf8e3924c0951d3"
    let call = RelayCall(to: owner, value: "0x0a", data: "0x")
    let program = try DelegatedWalletProgram.build(chainId: 1, account: owner, implementation: implementation,
                                                   calls: [call], sequence: "7", authorizationNonce: 3)
    XCTAssertEqual(program.count, 2)
    guard case .signAuthorization(let chainId, let target, let nonce) = program[0],
          case .signTypedData(let typedData) = program[1],
          let domain = typedData["domain"] as? [String: Any],
          let message = typedData["message"] as? [String: Any] else { return XCTFail("Unexpected wallet program") }
    XCTAssertEqual(chainId, 1)
    XCTAssertEqual(target, implementation)
    XCTAssertEqual(nonce, 3)
    XCTAssertEqual(domain["verifyingContract"] as? String, owner)
    XCTAssertEqual(message["nonce"] as? String, "7")
    XCTAssertEqual(message["keyHash"] as? String, "0x" + String(repeating: "0", count: 64))
  }

  func testDelegationStatusUsesRevokeTarget() throws {
    let json = """
    {"delegationStatus":"DELEGATION_STATUS_THIRD_PARTY_DELEGATED",
     "current":{"contract":{"address":"0x1111111111111111111111111111111111111111"}},
     "revoke":{"current":{"address":"0x2222222222222222222222222222222222222222"}}}
    """
    let status = try JSONDecoder().decode(DelegationStatus.self, from: Data(json.utf8))
    XCTAssertTrue(status.isActive)
    XCTAssertEqual(status.contractAddress, "0x2222222222222222222222222222222222222222")
  }

  func testDelegationIndicatorMustHaveExactEIP7702Shape() {
    let contract = "612373d7003d694220f7800eeaf8e3924c0951d3"
    XCTAssertEqual(DelegationStatusClient.delegatedContract(runtimeCode: "0xef0100" + contract)?.lowercased(), "0x" + contract)
    XCTAssertNil(DelegationStatusClient.delegatedContract(runtimeCode: "0xef0100" + contract + "00"))
    XCTAssertNil(DelegationStatusClient.delegatedContract(runtimeCode: "0x"))
  }

  func testRelayFeeDerivationUsesIntegerRounding() throws {
    let fee = RelayFeeDerivation(version: "1", kind: "PROVIDER_QUOTE", sourceId: "relay", policyVersion: "1",
      components: [.init(code: "network", amount: "101")], subsidizedAmount: "1", adjustmentBps: 100,
      adjustmentKind: "MARGIN", roundingMode: "CEIL")
    let digest = try fee.hash()
    XCTAssertNoThrow(try fee.validate(expectedHash: digest, expectedMaxFee: "101"))
    XCTAssertThrowsError(try fee.validate(expectedHash: digest, expectedMaxFee: "100"))
    XCTAssertThrowsError(try fee.validate(expectedHash: digest, expectedMaxFee: "101", maxAdjustmentBps: 99))
  }

  func testRelayCanonicalJSONMatchesJavaScriptOrdering() throws {
    let value: [String: Any] = ["z": [true, 3, NSNull()], "a": "a/b", "number": 0.0000001]
    XCTAssertEqual(try RelayDeterministicJSON.serialize(value), "{\"a\":\"a/b\",\"number\":1e-7,\"z\":[true,3,null]}")
    XCTAssertThrowsError(try RelayDeterministicJSON.serialize(["number": Double.infinity]))
  }

  func testPreflightBindsQuoteCallsAndSigner() throws {
    let owner = "0x7e5f4552091a69125d5dfcb7b8c2659029395bdf"
    let implementation = "0x612373d7003d694220f7800eeaf8e3924c0951d3"
    let zero = "0x" + String(repeating: "00", count: 32)
    let call = RelayCall(to: owner, value: "0x0", data: "0x")
    let program = try DelegatedWalletProgram.build(chainId: 1, account: owner, implementation: implementation,
                                                   calls: [call], sequence: "0", authorizationNonce: 0)
    let expected = RelayExpectedExecution(chainId: 1, account: owner, calls: [call], value: "0", walletProgram: program,
      walletCursor: 0, authorityCode: 2, authorityAddress: implementation, expectedPayer: "sponsor", quoteSigner: owner,
      chainIds: [1], clientRequestId: zero, policyBindingHash: zero, runtimeBindingHash: zero,
      maxAdjustmentBps: 100, maxAbsoluteFee: nil)
    let fee = RelayFeeDerivation(version: "1", kind: "PROVIDER_QUOTE", sourceId: "relay", policyVersion: "1",
      components: [], subsidizedAmount: "0", adjustmentBps: 0, adjustmentKind: "MARGIN", roundingMode: "FLOOR")
    let terms = RelayQuoteTerms(quoteId: zero, issuedAt: 100, expiresAt: 160, maxClockSkewSec: 0,
      payer: "sponsor", feeChainId: 1, feeToken: nil, maxFee: "0", feeDerivationHash: try fee.hash())
    let domain = RelayQuoteDomain(relayId: "relay", relayVersion: "1", environment: "production",
                                   chainSetHash: try RelayChainSetHash.hash([1]), quoteSigner: owner)
    let callsHash = try RelayCallHash.calls([call])
    let programHash = try RelayDeterministicJSON.hash(program.map(\.wire))
    let intent = try RelayCallHash.prepareIntent([call], value: "0")
    let bindings = RelayIntentBindings(prepareIntentHash: intent, callsHash: callsHash, policyBindingHash: zero,
      runtimeBindingHash: zero, authorityCode: 2, authorityAddress: implementation)
    let execution = RelayExecutionCommitment(chainId: 1, account: owner, authorityCode: 2, authorityAddress: implementation,
      value: "0", calls: [call], policyBindingHash: zero, runtimeBindingHash: zero, walletProgramHash: programHash,
      payer: "sponsor", feeChainId: 1, feeToken: nil, maxFee: "0", clientRequestId: zero)
    let continuation: [String: Any] = ["type": "test"]
    let binding = RelayResponseBinding(quoteDigest: try RelayQuoteDigest.hash(domain: domain, bindings: bindings, terms: terms),
      executionDigest: try RelayCallHash.execution(execution), callsHash: callsHash,
      providerContinuationHash: try RelayDeterministicJSON.hash(continuation), walletCursor: 0, clientRequestId: zero)
    let key = try XCTUnwrap(PrivateKey(data: Data(repeating: 0, count: 31) + Data([1])))
    let signature = try XCTUnwrap(key.sign(digest: RelayResponseSignature.digest(binding), curve: .secp256k1))
    let prepared = RelayPreparedExecution(executionId: "test", domain: domain, terms: terms, feeDerivation: fee,
      responseBinding: binding, responseSignature: "0x" + signature.hexString, calls: [call], value: "0",
      providerContinuation: continuation, walletProgram: program.map(\.wire), walletCursor: 0)
    XCTAssertNoThrow(try RelayPreflight.validate(prepared, expected: expected, now: 120))
    let altered = RelayPreparedExecution(executionId: "test", domain: domain, terms: terms, feeDerivation: fee,
      responseBinding: binding, responseSignature: "0x" + signature.hexString,
      calls: [RelayCall(to: implementation, value: "0x0", data: "0x")], value: "0",
      providerContinuation: continuation, walletProgram: program.map(\.wire), walletCursor: 0)
    XCTAssertThrowsError(try RelayPreflight.validate(altered, expected: expected, now: 120))
  }

  @MainActor
  func testAuthorizationSignsEIP7702PayloadForSelectedAccount() async throws {
    let service = WalletService(keychainService: UUID().uuidString, authenticate: { nil })
    try service.importPrivateKey(hex: String(repeating: "0", count: 63) + "1")
    defer { service.clear() }
    let owner = "0x7e5f4552091a69125d5dfcb7b8c2659029395bdf"
    let target = "0x612373d7003d694220f7800eeaf8e3924c0951d3"
    let authorization = try await DelegationSigner(wallet: service).signAuthorization(account: owner, chainId: 1, contract: target, nonce: 0)
    let targetBytes = try XCTUnwrap(Data(hexString: String(target.dropFirst(2))))
    let digest = Hash.keccak256(data: Data([0x05, 0xd7, 0x01, 0x94]) + targetBytes + Data([0x80]))
    let r = try XCTUnwrap(Data(hexString: String(authorization.r.dropFirst(2))))
    let s = try XCTUnwrap(Data(hexString: String(authorization.s.dropFirst(2))))
    let key = try XCTUnwrap(PublicKey.recover(signature: r + s + Data([authorization.yParity]), message: digest))
    XCTAssertEqual(Hash.keccak256(data: Data(key.uncompressed.data.dropFirst())).suffix(20).hexString, String(owner.dropFirst(2)))
  }
}
