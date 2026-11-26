import XCTest
import WalletCore
@testable import RainbowSwift

final class RelayManagedPlanningTests: XCTestCase {
  private let token = "0x" + String(repeating: "11", count: 20)
  private let account = "0x" + String(repeating: "22", count: 20)
  private func word(_ hex: String) -> String { String(repeating: "0", count: 64 - hex.count) + hex }

  func testRouteWithOptionalRecipientAndDestinationCallUsesNestedABIOffsets() throws {
    let call = RelayCall(to: token, value: "0x3", data: "0xab")
    let route = RelayAssetRoute(sourceAsset: .native, amount: .exactOutput(output: "32", maxInput: "65"),
      destination: .init(chainId: 8453, asset: .erc20(address: token)), recipient: account, calls: [call])
    // viem encodeAbiParameters(assetRouteIntentAbi): eight static head words + destination offset.
    let header = ["1", "1", "0", "0", "1", "20", "1", "41", "120"].map(word).joined()
    let dest = ["2105", "1", String(token.dropFirst(2)), "1", String(account.dropFirst(2)), "c0"].map(word).joined()
    let calls = ["1", "20", String(token.dropFirst(2)), "3", "60", "1"].map(word).joined() + "ab" + String(repeating: "0", count: 62)
    let abi = try XCTUnwrap(Data(hexString: header + dest + calls))
    XCTAssertEqual(try RelayCallHash.prepareIntent(route), "0x" + Hash.keccak256(data: abi).hexString)
    let payload = try route.wire()
    XCTAssertEqual(payload["amount"] as? [String: String], ["kind": "exact-output", "output": "32", "maxInput": "65"])
    XCTAssertEqual((payload["destination"] as? [String: Any])?["recipient"] as? String, account)
    var other = route
    other.recipient = nil
    XCTAssertNotEqual(try RelayCallHash.prepareIntent(other), try RelayCallHash.prepareIntent(route))
  }

  func testRouteOmissionDiffersFromExplicitZeroLimitAndZeroRecipient() throws {
    let dest = RelayChainAsset(chainId: 137, asset: .native)
    let noLimit = RelayAssetRoute(sourceAsset: .erc20(address: token), amount: .exactInput(input: "25"), destination: dest)
    let zeroLimit = RelayAssetRoute(sourceAsset: .erc20(address: token), amount: .exactInput(input: "25", minOutput: "0"), destination: dest)
    XCTAssertNotEqual(try RelayCallHash.prepareIntent(noLimit), try RelayCallHash.prepareIntent(zeroLimit))
    let payload = try noLimit.wire()
    XCTAssertEqual(payload["amount"] as? [String: String], ["kind": "exact-input", "input": "25"])
    XCTAssertNil((payload["destination"] as? [String: Any])?["calls"])
    var explicit = noLimit
    explicit.recipient = DelegationTransaction.zeroAddress
    XCTAssertNotEqual(try RelayCallHash.prepareIntent(noLimit), try RelayCallHash.prepareIntent(explicit))
  }

  func testFeePlanProbeAndFinalSourceBindDistinctTransferAmounts() throws {
    let asset = RelayChainAsset(chainId: 8453, asset: .erc20(address: "0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913"))
    let probe = try RelayExactCallFees.transfer(asset: asset, amount: "1")
    let final = try RelayExactCallFees.transfer(asset: asset, amount: "9007199254740993")
    let prefix = "0xa9059cbb" + word("261308557de7131997ab08e2ad1a2ba23c9fcb19")
    XCTAssertEqual(probe.data, prefix + word("1"))
    XCTAssertEqual(final.data, prefix + word("20000000000001"))
    XCTAssertEqual(final.value, "0x0")
    XCTAssertEqual(final.to, asset.asset.address)
    let requested = [RelayCall(to: account, value: "0x0", data: "0x")]
    XCTAssertNotEqual(try RelayCallHash.calls([probe] + requested), try RelayCallHash.calls([final] + requested))
    XCTAssertNotEqual(try RelayCallHash.prepareIntent(requested, value: "0"), try RelayCallHash.prepareIntent([final] + requested, value: "0"))
    XCTAssertThrowsError(try RelayExactCallFees.transfer(asset: .init(chainId: 1, asset: asset.asset), amount: "1"))
    XCTAssertThrowsError(try RelayExactCallFees.transfer(asset: .init(chainId: 8453, asset: .native), amount: "1"))
    XCTAssertThrowsError(try RelayExactCallFees.transfer(asset: asset, amount: "-1"))
  }

  func testRouteAuthorityAndWalletRequestShapes() throws {
    let steps = try DelegatedWalletProgram.build(chainId: 1, account: account, implementation: token,
      calls: [RelayCall(to: token, value: "0x0", data: "0x")], sequence: "0", authorizationNonce: 4)
    let parsed = try steps.map { try DelegatedWalletProgram.Request(wire: $0.wire) }
    XCTAssertEqual(try DelegatedWalletProgram.routeAuthority(parsed).code, 2)
    XCTAssertEqual(try DelegatedWalletProgram.routeAuthority(Array(parsed.dropFirst())).code, 1)
    let mismatched: DelegatedWalletProgram.Request = .signAuthorization(chainId: 1, address: account, nonce: 4)
    XCTAssertThrowsError(try DelegatedWalletProgram.routeAuthority([mismatched, parsed[1]]))
    let messages: [[String: Any]] = [["kind": "signMessage", "message": ["raw": "0x1234"]], ["kind": "signMessage", "message": ["text": "approve"]],
      ["kind": "sendTransaction", "transaction": ["chainId": 1, "to": token, "data": "0x", "value": "123"]]]
    let generic = try messages.map(DelegatedWalletProgram.Request.init(wire:))
    XCTAssertEqual(try RelayDeterministicJSON.hash(messages), try RelayDeterministicJSON.hash(generic.map(\.wire)))
    XCTAssertEqual(try DelegatedWalletProgram.routeAuthority(generic).code, 0)
    XCTAssertThrowsError(try DelegatedWalletProgram.Request(wire: ["kind": "signMessage", "message": ["raw": "0x", "text": "also"]]))
    XCTAssertThrowsError(try DelegatedWalletProgram.Request(wire: ["kind": "signAuthorization", "authorization": ["chainId": true, "address": token, "nonce": 1]]))
  }

  func testPinnedRouteQuoteBindsDestinationWhileSourceIsProviderSupplied() throws {
    let signer = "0x7e5f4552091a69125d5dfcb7b8c2659029395bdf"
    let key = try XCTUnwrap(PrivateKey(data: Data(repeating: 0, count: 31) + Data([1])))
    let zero = "0x" + word("0")
    let route = RelayAssetRoute(sourceAsset: .native, amount: .exactInput(input: "5", minOutput: "2"),
      destination: .init(chainId: 8453, asset: .erc20(address: token)), recipient: account)
    let source = [RelayCall(to: account, value: "0x5", data: "0xab")]
    let program: [DelegatedWalletProgram.Request] = [.signText("confirm provider route")]
    let fee = RelayFeeDerivation(version: "1", kind: "PROVIDER_QUOTE", sourceId: "route", policyVersion: "1", components: [],
      subsidizedAmount: "0", adjustmentBps: 0, adjustmentKind: "BUFFER", roundingMode: "FLOOR")
    let terms = RelayQuoteTerms(quoteId: zero, issuedAt: 100, expiresAt: 160, maxClockSkewSec: 0, payer: "sponsor",
      feeChainId: 1, feeToken: nil, maxFee: "0", feeDerivationHash: try fee.hash())
    let domain = RelayQuoteDomain(relayId: "relay", relayVersion: "1", environment: "production",
      chainSetHash: try RelayChainSetHash.hash([1, 8453]), quoteSigner: signer)
    let callsHash = try RelayCallHash.calls(source), routeHash = try RelayCallHash.prepareIntent(route)
    let authority = DelegationTransaction.zeroAddress
    let bindings = RelayIntentBindings(prepareIntentHash: routeHash, callsHash: callsHash, policyBindingHash: zero,
      runtimeBindingHash: zero, authorityCode: 0, authorityAddress: authority)
    let execution = RelayExecutionCommitment(chainId: 1, account: account, authorityCode: 0, authorityAddress: authority,
      value: "5", calls: source, policyBindingHash: zero, runtimeBindingHash: zero,
      walletProgramHash: try RelayDeterministicJSON.hash(program.map(\.wire)), payer: "sponsor", feeChainId: 1, feeToken: nil, maxFee: "0", clientRequestId: zero)
    let continuation = ["type": "route"]
    let binding = RelayResponseBinding(quoteDigest: try RelayQuoteDigest.hash(domain: domain, bindings: bindings, terms: terms),
      executionDigest: try RelayCallHash.execution(execution), callsHash: callsHash,
      providerContinuationHash: try RelayDeterministicJSON.hash(continuation), walletCursor: 0, clientRequestId: zero)
    let signature = try XCTUnwrap(key.sign(digest: RelayResponseSignature.digest(binding), curve: .secp256k1))
    let prepared = RelayPreparedExecution(executionId: "route", domain: domain, terms: terms, feeDerivation: fee,
      responseBinding: binding, responseSignature: "0x" + signature.hexString, calls: source, value: "5",
      providerContinuation: continuation, walletProgram: program.map(\.wire), walletCursor: 0)
    var expected = RelayExpectedExecution(chainId: 1, account: account, calls: source, value: "5", walletProgram: program,
      walletCursor: 0, authorityCode: 0, authorityAddress: authority, expectedPayer: "sponsor", quoteSigner: signer,
      chainIds: [1, 8453], clientRequestId: zero, policyBindingHash: zero, runtimeBindingHash: zero, maxAdjustmentBps: 100, maxAbsoluteFee: nil)
    expected.requestedIntentHash = routeHash
    XCTAssertNoThrow(try RelayPreflight.validate(prepared, expected: expected, now: 120))
    var changed = route
    changed.recipient = token
    expected.requestedIntentHash = try RelayCallHash.prepareIntent(changed)
    XCTAssertThrowsError(try RelayPreflight.validate(prepared, expected: expected, now: 120))
  }
}
