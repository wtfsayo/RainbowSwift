// Port of @rainbow-me/sdk dist/index.js:8755-8814,8904-9004,9054-9101 (src/actions/internal/preflightRelay.ts).
import Foundation

struct RelayPreparedExecution {
  let executionId: String
  let domain: RelayQuoteDomain
  let terms: RelayQuoteTerms
  let feeDerivation: RelayFeeDerivation
  let responseBinding: RelayResponseBinding
  let responseSignature: String
  let calls: [RelayCall]
  let value: String
  let providerContinuation: [String: Any]
  let walletProgram: [[String: Any]]
  let walletCursor: UInt32
}

struct RelayExpectedExecution {
  let chainId: Int
  let account: String
  let calls: [RelayCall]
  let value: String
  let walletProgram: [DelegatedWalletProgram.Request]
  var walletCursor: UInt32
  let authorityCode: UInt8
  let authorityAddress: String
  let expectedPayer: String
  let quoteSigner: String
  let chainIds: [Int]
  let clientRequestId: String
  let policyBindingHash: String
  let runtimeBindingHash: String
  let maxAdjustmentBps: UInt32
  let maxAbsoluteFee: String?
  // ERC-20 fee plans prepend a transfer to the fixed source, while routes bind a distinct asset intent.
  var requestedIntentHash: String? = nil
}

enum RelayPreflight {
  enum Failure: Error { case sourceMismatch, walletProgramMismatch, invalidTime }

  static func validate(_ prepared: RelayPreparedExecution, expected: RelayExpectedExecution, now: Int64) throws {
    let fixedSource = try RelayCallHash.prepareIntent(expected.calls, value: expected.value)
    guard try fixedSource == RelayCallHash.prepareIntent(prepared.calls, value: prepared.value) else { throw Failure.sourceMismatch }
    let requestedIntent = expected.requestedIntentHash ?? fixedSource
    let programHash = try RelayDeterministicJSON.hash(expected.walletProgram.map(\.wire))
    guard try RelayDeterministicJSON.hash(prepared.walletProgram) == programHash else { throw Failure.walletProgramMismatch }
    let callsHash = try RelayCallHash.calls(expected.calls)
    let bindings = RelayIntentBindings(prepareIntentHash: requestedIntent, callsHash: callsHash,
      policyBindingHash: expected.policyBindingHash, runtimeBindingHash: expected.runtimeBindingHash,
      authorityCode: expected.authorityCode, authorityAddress: expected.authorityAddress)
    let domain = RelayQuoteDomain(relayId: prepared.domain.relayId, relayVersion: prepared.domain.relayVersion,
      environment: prepared.domain.environment, chainSetHash: try RelayChainSetHash.hash(expected.chainIds), quoteSigner: expected.quoteSigner)
    let quoteDigest = try RelayQuoteDigest.hash(domain: domain, bindings: bindings, terms: prepared.terms)
    try prepared.feeDerivation.validate(expectedHash: prepared.terms.feeDerivationHash,
      expectedMaxFee: prepared.terms.maxFee, maxAdjustmentBps: expected.maxAdjustmentBps, maxAbsoluteFee: expected.maxAbsoluteFee)
    let executionDigest = try RelayCallHash.execution(RelayExecutionCommitment(
      chainId: expected.chainId, account: expected.account, authorityCode: expected.authorityCode,
      authorityAddress: expected.authorityAddress, value: expected.value, calls: expected.calls,
      policyBindingHash: expected.policyBindingHash, runtimeBindingHash: expected.runtimeBindingHash,
      walletProgramHash: programHash, payer: prepared.terms.payer, feeChainId: prepared.terms.feeChainId,
      feeToken: prepared.terms.feeToken, maxFee: prepared.terms.maxFee, clientRequestId: expected.clientRequestId))
    guard prepared.terms.issuedAt <= UInt64(Int64.max), prepared.terms.expiresAt <= UInt64(Int64.max) else { throw Failure.invalidTime }
    let binding = RelayResponseBinding(quoteDigest: quoteDigest, executionDigest: executionDigest, callsHash: callsHash,
      providerContinuationHash: try RelayDeterministicJSON.hash(prepared.providerContinuation), walletCursor: expected.walletCursor,
      clientRequestId: expected.clientRequestId)
    guard prepared.walletCursor == prepared.responseBinding.walletCursor else { throw RelayPreparedBinding.Failure.invalidCursor }
    try RelayPreparedBinding.validate(response: prepared.responseBinding, expected: binding, signature: prepared.responseSignature,
      responseSigner: prepared.domain.quoteSigner, expectedSigner: expected.quoteSigner,
      responseChainSetHash: prepared.domain.chainSetHash, expectedChainSetHash: domain.chainSetHash,
      payer: prepared.terms.payer, expectedPayer: expected.expectedPayer,
      issuedAt: Int64(prepared.terms.issuedAt), expiresAt: Int64(prepared.terms.expiresAt),
      maxClockSkewSec: Int64(prepared.terms.maxClockSkewSec), now: now, walletProgramCount: prepared.walletProgram.count)
  }
}
