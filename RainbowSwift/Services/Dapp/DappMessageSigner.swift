import Foundation
import WalletCore

/// Signs the exact bytes supplied to personal_sign and EIP-712 v4 payloads.
enum DappMessageSigner {
  enum SigningError: Error {
    case invalidMessage, invalidTypedData, signingFailed
  }

  static func personal(_ message: Data, key: PrivateKey) throws -> String {
    let prefix = Data("\u{19}Ethereum Signed Message:\n\(message.count)".utf8)
    let digest = Hash.keccak256(data: prefix + message)
    guard var signature = key.sign(digest: digest, curve: .secp256k1), signature.count == 65,
          signature[64] <= 1 else { throw SigningError.signingFailed }
    signature[64] += 27
    return "0x" + signature.hexString
  }

  static func personalHex(_ message: String, key: PrivateKey) throws -> String {
    guard message.hasPrefix("0x"), let bytes = Data(hexString: String(message.dropFirst(2))) else {
      throw SigningError.invalidMessage
    }
    return try personal(bytes, key: key)
  }

  static func typedData(_ json: String, key: PrivateKey) throws -> String {
    guard let data = json.data(using: .utf8),
          (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else {
      throw SigningError.invalidTypedData
    }
    let result = EthereumMessageSigner.signTypedMessage(privateKey: key, messageJson: json)
    let hex = result.hasPrefix("0x") ? String(result.dropFirst(2)) : result
    guard let bytes = Data(hexString: hex), bytes.count == 65 else { throw SigningError.signingFailed }
    return "0x" + bytes.hexString
  }
}
