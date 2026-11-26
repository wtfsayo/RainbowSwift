import CommonCrypto
import Darwin
import Foundation
import Security

// rainbow/src/handlers/aesEncryption.ts and
// react-native-aes-crypto/ios/RCTAes/lib/AesCrypt.m (Rainbow v2.0.50).
enum RainbowBackupCipher {
  private struct Envelope: Codable {
    let cipher: Data
    let iv: String
    let salt: String
  }

  static func encrypt(_ plaintext: Data, password: String) throws -> Data {
    let salt = try randomBase64(count: 16)
    let iv = try randomBase64(count: 32)
    let cipher = try crypt(CCOperation(kCCEncrypt), plaintext, password: password, salt: salt, iv: iv)
    let encoder = JSONEncoder()
    // JSON.stringify({ cipher, iv, salt }) does not escape slashes in base64.
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(Envelope(cipher: cipher, iv: iv, salt: salt))
  }

  static func decrypt(_ data: Data, password: String) throws -> Data {
    guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
          Data(base64Encoded: envelope.iv)?.count == 32,
          Data(base64Encoded: envelope.salt)?.count == 16,
          !envelope.cipher.isEmpty, envelope.cipher.count.isMultiple(of: Int(kCCBlockSizeAES128))
    else { throw CloudBackupError.invalidBackup }
    return try crypt(CCOperation(kCCDecrypt), envelope.cipher, password: password, salt: envelope.salt, iv: envelope.iv)
  }

  private static func randomBase64(count: Int) throws -> String {
    var bytes = Data(count: count)
    let status = bytes.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, count, $0.baseAddress!) }
    guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    return bytes.base64EncodedString()
  }

  // AesCrypt.fromHex passes *pairs of base64 characters* to strtol, not a base64 decoder.
  // Prefixes such as "1Z" and "+a" consequently produce 1 and 10. CBC consumes the first 16 bytes.
  private static func nativeIV(_ base64: String) -> [UInt8] {
    base64.withCString { chars in
      withUnsafeTemporaryAllocation(of: CChar.self, capacity: 3) { pair in
        pair[2] = 0
        return (0..<Int(kCCBlockSizeAES128)).map { i in
          pair[0] = chars[2 * i]
          pair[1] = chars[2 * i + 1]
          return UInt8(truncatingIfNeeded: strtol(pair.baseAddress!, nil, 16))
        }
      }
    }
  }

  private static func crypt(_ operation: CCOperation, _ input: Data, password: String, salt: String, iv: String) throws -> Data {
    try withUnsafeTemporaryAllocation(of: UInt8.self, capacity: Int(kCCKeySizeAES256)) { key in
      defer { key.initialize(repeating: 0) }
      let passwordLength = password.utf8.count
      // The native PBKDF consumes the UTF-8 salt *string*, not the original 16 random bytes.
      let status = password.withCString { passwordBytes in
        salt.utf8CString.withUnsafeBytes { saltBytes in
          CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), passwordBytes, passwordLength,
                               saltBytes.bindMemory(to: UInt8.self).baseAddress, saltBytes.count - 1,
                               CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA512), 5000, key.baseAddress, key.count)
        }
      }
      guard status == kCCSuccess else { throw CloudBackupError.encryptionFailed }

      var output = Data(count: input.count + Int(kCCBlockSizeAES128))
      var written = 0
      let cryptStatus = nativeIV(iv).withUnsafeBytes { ivBytes in
        input.withUnsafeBytes { source in
          output.withUnsafeMutableBytes { destination in
            CCCrypt(operation, CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                    key.baseAddress, key.count, ivBytes.baseAddress, source.baseAddress, source.count,
                    destination.baseAddress, destination.count, &written)
          }
        }
      }
      guard cryptStatus == kCCSuccess else {
        throw operation == CCOperation(kCCDecrypt) ? CloudBackupError.decryptionFailed : CloudBackupError.encryptionFailed
      }
      output.count = written
      return output
    }
  }
}
