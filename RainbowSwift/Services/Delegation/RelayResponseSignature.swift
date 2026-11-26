// Port of @rainbow-me/sdk dist/index.js:8681-8753 (src/relay/responseDigest.ts).
import Foundation
import WalletCore

struct RelayResponseBinding: Equatable {
  let quoteDigest: String
  let executionDigest: String
  let callsHash: String
  let providerContinuationHash: String
  let walletCursor: UInt32
  let clientRequestId: String
}

enum RelayResponseSignature {
  enum Failure: Error { case invalidSigner, invalidBinding, invalidSignature }

  private static let domainType = "EIP712Domain(string name,string version)"
  private static let bindingType = "PrepareResponseBinding(bytes32 quoteDigest,bytes32 executionDigest,bytes32 callsHash,bytes32 providerContinuationHash,uint32 walletCursor,bytes32 clientRequestId)"

  static func digest(_ binding: RelayResponseBinding) throws -> Data {
    func bytes32(_ hex: String) throws -> Data {
      guard hex.hasPrefix("0x"), let value = Data(hexString: String(hex.dropFirst(2))), value.count == 32 else {
        throw Failure.invalidBinding
      }
      return value
    }
    func hash(_ text: String) -> Data { Hash.keccak256(data: Data(text.utf8)) }
    let domain = Hash.keccak256(data: hash(domainType) + hash("RainbowRelayPrepare") + hash("1"))
    var cursor = Data(repeating: 0, count: 28)
    var bigEndian = binding.walletCursor.bigEndian
    withUnsafeBytes(of: &bigEndian) { cursor.append(contentsOf: $0) }
    var encoded = hash(bindingType)
    encoded.append(try bytes32(binding.quoteDigest))
    encoded.append(try bytes32(binding.executionDigest))
    encoded.append(try bytes32(binding.callsHash))
    encoded.append(try bytes32(binding.providerContinuationHash))
    encoded.append(cursor)
    encoded.append(try bytes32(binding.clientRequestId))
    return Hash.keccak256(data: Data([0x19, 0x01]) + domain + Hash.keccak256(data: encoded))
  }

  static func verify(_ binding: RelayResponseBinding, signature: String, signer: String) throws -> Bool {
    guard AddressValidation.isValidAddress(signer) else { throw Failure.invalidSigner }
    guard signer != DelegationTransaction.zeroAddress else { return false }
    guard signature.hasPrefix("0x"), var bytes = Data(hexString: signature), bytes.count == 65 else {
      throw Failure.invalidSignature
    }
    if bytes[64] == 27 || bytes[64] == 28 { bytes[64] -= 27 }
    guard bytes[64] <= 1, let key = PublicKey.recover(signature: bytes, message: try digest(binding)) else {
      throw Failure.invalidSignature
    }
    let uncompressed = key.uncompressed.data
    guard uncompressed.count == 65 else { throw Failure.invalidSignature }
    let address = Hash.keccak256(data: Data(uncompressed.dropFirst())).suffix(20).hexString
    return address.lowercased() == signer.dropFirst(2).lowercased()
  }
}
