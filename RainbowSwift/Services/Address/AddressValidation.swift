import Foundation
import WalletCore

enum NameService {
  case ens, unstoppable
}

enum AddressValidation {
  private static let unstoppableSuffixes: Set<String> = [
    "888", "bitcoin", "blockchain", "crypto", "dao", "nft", "wallet", "x", "zil"
  ]

  static func looksLikeAddress(_ input: String) -> Bool {
    guard input.hasPrefix("0x"), input.utf8.count == 42 else { return false }
    return input.utf8.dropFirst(2).allSatisfy(isHexDigit)
  }

  static func isValidAddress(_ input: String) -> Bool {
    guard looksLikeAddress(input) else { return false }
    return input == input.lowercased() || input == checksumAddress(input)
  }

  static func checksumAddress(_ input: String) -> String {
    guard looksLikeAddress(input) else { return input }
    let lower = String(input.dropFirst(2)).lowercased()
    let hash = Array(Hash.keccak256(data: Data(lower.utf8)))
    let checksummed = lower.utf8.enumerated().map { index, byte -> UInt8 in
      let nibble = index.isMultiple(of: 2) ? hash[index / 2] >> 4 : hash[index / 2] & 0x0f
      return byte >= 97 && byte <= 102 && nibble >= 8 ? byte - 32 : byte
    }
    return "0x" + String(decoding: checksummed, as: UTF8.self)
  }

  static func getNameService(_ input: String) -> NameService? {
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.hasPrefix("0x"), let dot = name.lastIndex(of: ".") else { return nil }
    if unstoppableSuffixes.contains(String(name[name.index(after: dot)...]).lowercased()) {
      return .unstoppable
    }
    return normalizedASCIIName(name) == nil ? nil : .ens
  }

  static func isValidAddressOrDomainFormat(_ input: String) -> Bool {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    return looksLikeAddress(value) || getNameService(value) != nil
  }

  static func sanitizeSeedPhrase(_ input: String) -> String {
    input.replacingOccurrences(of: "\r\n", with: " ")
      .replacingOccurrences(of: "\r", with: " ")
      .replacingOccurrences(of: "\n", with: " ")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .split(separator: " ").joined(separator: " ")
  }

  static func isValidPrivateKey(_ input: String) -> Bool {
    guard input.utf16.count >= 64 else { return false }
    let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let hex = trimmed.hasPrefix("0x") ? trimmed.dropFirst(2) : trimmed[...]
    return hex.utf8.allSatisfy(isHexDigit)
  }

  static func isValidSeedPhrase(_ input: String) -> Bool {
    let phrase = sanitizeSeedPhrase(input)
    return phrase.split(separator: " ").count >= 12 && Mnemonic.isValid(mnemonic: phrase)
  }

  static func isValidWallet(_ input: String) -> Bool {
    !input.isEmpty && (isValidPrivateKey(input) || isValidSeedPhrase(input) || isValidAddressOrDomainFormat(input))
  }

  private static func isHexDigit(_ byte: UInt8) -> Bool {
    (48...57).contains(byte) || (65...70).contains(byte) || (97...102).contains(byte)
  }

  // ENSIP-15 is broader than this conservative ASCII-only subset.
  static func normalizedASCIIName(_ name: String) -> String? {
    guard !name.isEmpty, name.utf8.allSatisfy({ $0 < 128 }) else { return nil }
    let lower = name.lowercased()
    let labels = lower.split(separator: ".", omittingEmptySubsequences: false)
    guard labels.allSatisfy({ label in
      !label.isEmpty && label.utf8.allSatisfy {
        (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
      }
    }) else { return nil }
    return lower
  }
}
