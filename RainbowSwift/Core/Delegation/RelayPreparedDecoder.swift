// Port of @rainbow-me/sdk dist/index.js:12200-12377,12386-12409,12438-12510,12647-12653.
import CoreFoundation
import Foundation

enum RelayPreparedDecoder {
  enum Failure: Error { case malformed }

  private static func object(_ value: Any?) throws -> [String: Any] {
    guard let result = value as? [String: Any] else { throw Failure.malformed }; return result
  }
  private static func text(_ value: Any?) throws -> String {
    guard let result = value as? String, !result.isEmpty else { throw Failure.malformed }; return result
  }
  static func integer(_ value: Any?) throws -> Int {
    guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite,
          n.doubleValue.rounded() == n.doubleValue, n.doubleValue >= 0,
          n.doubleValue <= 9_007_199_254_740_991 else { throw Failure.malformed }
    return n.intValue
  }

  static func feeDerivation(_ value: Any?) throws -> RelayFeeDerivation {
    let fee = try object(value)
    guard let components = fee["components"] as? [[String: Any]], let bps = try UInt32(exactly: integer(fee["adjustmentBps"])) else { throw Failure.malformed }
    return try RelayFeeDerivation(version: text(fee["version"]), kind: text(fee["kind"]),
      sourceId: text(fee["sourceId"]), policyVersion: text(fee["policyVersion"]),
      components: components.map { try .init(code: text($0["code"]), amount: text($0["amount"])) },
      subsidizedAmount: text(fee["subsidizedAmount"]), adjustmentBps: bps,
      adjustmentKind: text(fee["adjustmentKind"]), roundingMode: text(fee["roundingMode"]))
  }

  static func decode(_ response: [String: Any]) throws -> RelayPreparedExecution {
    func timestamp(_ value: Any?) throws -> UInt64 {
      let digits = try text(value)
      guard digits.utf8.allSatisfy({ (48...57).contains($0) }), let result = UInt64(digits) else { throw Failure.malformed }; return result
    }
    let prepared = try object(response["preparedExecution"])
    let commitment = try object(prepared["prepareCommitment"])
    let providerTerms = try object(commitment["providerTerms"])
    let domainObject = try object(providerTerms["relayDomain"])
    let domain = try RelayQuoteDomain(relayId: text(domainObject["relayId"]), relayVersion: text(domainObject["relayVersion"]),
      environment: text(domainObject["environment"]), chainSetHash: text(domainObject["chainSetHash"]), quoteSigner: text(domainObject["quoteSigner"]))
    let termsObject = try object(providerTerms["quoteTerms"])
    let feeAsset = try object(termsObject["feeAsset"])
    let kind = try text(feeAsset["kind"])
    guard kind == "native" || kind == "erc20" else { throw Failure.malformed }
    let skew = try integer(termsObject["maxClockSkewSec"])
    guard skew <= Int(UInt32.max) else { throw Failure.malformed }
    let terms = try RelayQuoteTerms(quoteId: text(termsObject["quoteId"]), issuedAt: timestamp(termsObject["issuedAt"]),
      expiresAt: timestamp(termsObject["expiresAt"]), maxClockSkewSec: UInt32(skew), payer: text(termsObject["payer"]),
      feeChainId: integer(feeAsset["chainId"]), feeToken: kind == "erc20" ? text(feeAsset["address"]) : nil,
      maxFee: text(termsObject["maxFee"]), feeDerivationHash: text(termsObject["feeDerivationHash"]))
    guard ["sponsor", "user"].contains(terms.payer), terms.feeToken.map(AddressValidation.isValidAddress) ?? true else { throw Failure.malformed }
    let fee = try feeDerivation(providerTerms["feeDerivation"])
    let responseBinding = try object(commitment["responseBinding"])
    let cursor = try integer(responseBinding["walletCursor"])
    let preparedCursor = try integer(prepared["walletCursor"])
    guard cursor <= Int(UInt32.max), preparedCursor <= Int(UInt32.max),
          let program = prepared["walletProgram"] as? [[String: Any]] else { throw Failure.malformed }
    let binding = try RelayResponseBinding(quoteDigest: text(responseBinding["quoteDigest"]),
      executionDigest: text(responseBinding["executionDigest"]), callsHash: text(responseBinding["callsHash"]),
      providerContinuationHash: text(responseBinding["providerContinuationHash"]), walletCursor: UInt32(cursor),
      clientRequestId: text(responseBinding["clientRequestId"]))
    let source = try object(prepared["sourceExecution"])
    guard let sourceCalls = source["calls"] as? [[String: Any]] else { throw Failure.malformed }
    let calls = try sourceCalls.map { raw in
      let call = try RelayCall(to: text(raw["to"]), value: text(raw["value"]), data: text(raw["data"]))
      guard AddressValidation.isValidAddress(call.to), call.value.hasPrefix("0x") else { throw Failure.malformed }
      return call
    }
    let value = try text(source["value"])
    guard value.utf8.allSatisfy({ (48...57).contains($0) }), preparedCursor <= program.count else { throw Failure.malformed }
    let continuation = try object(prepared["providerContinuation"])
    _ = try text(continuation["type"])
    return try RelayPreparedExecution(executionId: text(prepared["executionId"]), domain: domain, terms: terms,
      feeDerivation: fee, responseBinding: binding, responseSignature: text(commitment["responseSignature"]),
      calls: calls, value: value, providerContinuation: continuation,
      walletProgram: program.map { try DelegatedWalletProgram.Request(wire: $0).wire }, walletCursor: UInt32(preparedCursor))
  }
}
