// Port of @rainbow-me/sdk dist/index.js:8192-8206,8513-8603 (src/relay/quoteDigest.ts).
import Foundation
import WalletCore

struct RelayQuoteDomain {
  let relayId: String
  let relayVersion: String
  let environment: String
  let chainSetHash: String
  let quoteSigner: String
}

struct RelayIntentBindings {
  let prepareIntentHash: String
  let callsHash: String
  let policyBindingHash: String
  let runtimeBindingHash: String
  let authorityCode: UInt8
  let authorityAddress: String
}

struct RelayQuoteTerms {
  let quoteId: String
  let issuedAt: UInt64
  let expiresAt: UInt64
  let maxClockSkewSec: UInt32
  let payer: String
  let feeChainId: Int
  let feeToken: String?
  let maxFee: String
  let feeDerivationHash: String
}

enum RelayQuoteDigest {
  enum Failure: Error { case invalidValue }

  static func hash(domain: RelayQuoteDomain, bindings: RelayIntentBindings, terms: RelayQuoteTerms) throws -> String {
    guard terms.feeChainId >= 0, terms.payer == "user" || terms.payer == "sponsor" else { throw Failure.invalidValue }
    let relayId = string(domain.relayId)
    let environment = string(domain.environment)
    var dynamicDomain = word(160)
    dynamicDomain.append(try uint(domain.relayVersion))
    dynamicDomain.append(word(160 + relayId.count))
    dynamicDomain.append(try bytes32(domain.chainSetHash))
    dynamicDomain.append(try address(domain.quoteSigner))
    dynamicDomain.append(relayId)
    dynamicDomain.append(environment)
    var staticBindings = try bytes32(bindings.prepareIntentHash)
    staticBindings.append(try bytes32(bindings.callsHash))
    staticBindings.append(try bytes32(bindings.policyBindingHash))
    staticBindings.append(try bytes32(bindings.runtimeBindingHash))
    staticBindings.append(word(Int(bindings.authorityCode)))
    staticBindings.append(try address(bindings.authorityAddress))
    let feeAddress = terms.feeToken ?? "0x0000000000000000000000000000000000000000"
    var staticTerms = try bytes32(terms.quoteId)
    staticTerms.append(try uint(String(terms.issuedAt)))
    staticTerms.append(try uint(String(terms.expiresAt)))
    staticTerms.append(word(Int(terms.maxClockSkewSec)))
    staticTerms.append(word(terms.payer == "user" ? 0 : 1))
    staticTerms.append(word(terms.feeChainId))
    staticTerms.append(word(terms.feeToken == nil ? 0 : 1))
    staticTerms.append(try address(feeAddress))
    staticTerms.append(try uint(terms.maxFee))
    staticTerms.append(try bytes32(terms.feeDerivationHash))
    return "0x" + Hash.keccak256(data: word(17 * 32) + staticBindings + staticTerms + dynamicDomain).hexString
  }

  private static func word(_ value: Int) -> Data {
    let bytes = Data.bigEndianInt(value)
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }

  private static func uint(_ value: String) throws -> Data {
    guard !value.isEmpty, value.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { throw Failure.invalidValue }
    let digits = String(value.drop(while: { $0 == "0" }))
    guard digits.count <= 78 else { throw Failure.invalidValue }
    let bytes = Data.bigEndianDecimal(digits)
    guard bytes.count <= 32 else { throw Failure.invalidValue }
    return Data(repeating: 0, count: 32 - bytes.count) + bytes
  }

  private static func bytes32(_ value: String) throws -> Data {
    guard value.hasPrefix("0x"), let bytes = Data(hexString: String(value.dropFirst(2))), bytes.count == 32 else { throw Failure.invalidValue }
    return bytes
  }

  private static func address(_ value: String) throws -> Data {
    guard AddressValidation.looksLikeAddress(value), let bytes = Data(hexString: String(value.dropFirst(2))) else { throw Failure.invalidValue }
    return Data(repeating: 0, count: 12) + bytes
  }

  private static func string(_ value: String) -> Data {
    let bytes = Data(value.utf8)
    return word(bytes.count) + bytes + Data(repeating: 0, count: (32 - bytes.count % 32) % 32)
  }
}
