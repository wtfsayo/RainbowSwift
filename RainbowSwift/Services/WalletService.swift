import Foundation
import WalletCore
import Security

/// Holds the active signing key: an HD wallet (Rainbow's default EVM path) or an imported private key.
/// Every signer builds an `EthereumSigningInput` without a key and passes it to `sign(_:)`.
final class WalletService {
  static let shared = WalletService()

  /// Rainbow's default EVM derivation path.
  static let evmDerivationPath = "m/44'/60'/0'/0/0"

  private enum Secret {
    case hd(HDWallet, Int)
    case privateKey(PrivateKey)
  }

  private var secret: Secret?

  private let keychainService: String

  init(keychainService: String = Bundle.main.bundleIdentifier ?? "RainbowSwift") {
    self.keychainService = keychainService
  }

  func saveSelectedSecret(for id: UUID) throws {
    let payload: String
    switch secret {
    case .hd(let wallet, _): payload = "mnemonic:" + wallet.mnemonic
    case .privateKey(let key): payload = "privateKey:" + key.data.hexString
    case nil: throw WalletError.noWallet
    }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: id.uuidString,
    ]
    let data = Data(payload.utf8)
    let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    if status == errSecItemNotFound {
      var attributes = query
      attributes[kSecValueData as String] = data
      attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else { throw WalletError.keychain }
    } else if status != errSecSuccess {
      throw WalletError.keychain
    }
  }

  func selectSecret(for id: UUID?, index: Int = 0) {
    secret = nil
    guard let id else { return }
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: id.uuidString,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var result: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
          let data = result as? Data, let payload = String(data: data, encoding: .utf8) else { return }
    if payload.hasPrefix("mnemonic:") {
      if let wallet = HDWallet(mnemonic: String(payload.dropFirst("mnemonic:".count)), passphrase: "", check: true) {
        secret = .hd(wallet, index)
      }
    } else if payload.hasPrefix("privateKey:") {
      try? importPrivateKey(hex: String(payload.dropFirst("privateKey:".count)))
    }
  }

  func removeSecret(for id: UUID) throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: id.uuidString,
    ]
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { throw WalletError.keychain }
  }

  /// Whether the Keychain holds a secret for `id` (the wallet group id), without reading it.
  /// Throws `WalletError.keychain` when the Keychain itself fails, so callers can tell "missing" from "unreadable".
  func hasSecret(for id: UUID) throws -> Bool {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: keychainService,
      kSecAttrAccount as String: id.uuidString,
      kSecReturnAttributes as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    switch SecItemCopyMatching(query as CFDictionary, nil) {
    case errSecSuccess: return true
    case errSecItemNotFound: return false
    default: throw WalletError.keychain
    }
  }

  // MARK: Lifecycle

  /// Generates a fresh 12-word BIP39 wallet (128 bits of entropy).
  func createWallet() throws {
    guard let wallet = HDWallet(strength: 128, passphrase: "") else { throw WalletError.invalidMnemonic }
    secret = .hd(wallet, 0)
  }

  /// Restores from a recovery phrase (input already sanitized by the caller or not).
  func importWallet(mnemonic: String) throws {
    let cleaned = mnemonic.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard Mnemonic.isValid(mnemonic: cleaned),
          let wallet = HDWallet(mnemonic: cleaned, passphrase: "", check: true)
    else { throw WalletError.invalidMnemonic }
    secret = .hd(wallet, 0)
  }

  /// Restores from a raw secp256k1 private key (hex, with or without 0x).
  func importPrivateKey(hex: String) throws {
    let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    let body = trimmed.hasPrefix("0x") ? String(trimmed.dropFirst(2)) : trimmed
    guard let data = Data(hexString: body), let key = PrivateKey(data: data) else { throw WalletError.invalidPrivateKey }
    secret = .privateKey(key)
  }

  func clear() {
    secret = nil
  }

  /// The recovery phrase, or "" for private-key and watch-only accounts.
  var mnemonic: String {
    if case .hd(let wallet, _) = secret { return wallet.mnemonic }
    return ""
  }

  // MARK: Keys

  func signingKey() throws -> PrivateKey {
    switch secret {
    case .hd(let wallet, let index): wallet.getKey(coin: .ethereum, derivationPath: "m/44'/60'/0'/0/\(index)")
    case .privateKey(let key): key
    case nil: throw WalletError.noWallet
    }
  }

  func deriveAccount(groupID: UUID, index: Int) throws -> String {
    guard index >= 0 else { throw WalletError.noWallet }
    selectSecret(for: groupID, index: index)
    guard case .hd = secret else { throw WalletError.noWallet }
    return try ethereumAddress()
  }

  /// EIP-55 address of the active key.
  func ethereumAddress() throws -> String {
    CoinType.ethereum.deriveAddress(privateKey: try signingKey())
  }

  // MARK: Signing

  /// Signs a fully built input with the active key. Returns the raw transaction hex (no 0x).
  func sign(_ input: EthereumSigningInput) throws -> String {
    var keyed = input
    keyed.privateKey = try signingKey().data
    let output: EthereumSigningOutput = AnySigner.sign(input: keyed, coin: .ethereum)
    guard output.error == .ok else { throw WalletError.signingFailed(output.errorMessage) }
    return output.encoded.hexString
  }
}

// MARK: - Errors

enum WalletError: LocalizedError {
  case invalidMnemonic, invalidPrivateKey, invalidAddress, noWallet, keychain
  case signingFailed(String)

  var errorDescription: String? {
    switch self {
    case .invalidMnemonic: "That backup phrase doesn't look right"
    case .invalidPrivateKey: "That private key doesn't look right"
    case .invalidAddress: "That address doesn't look right"
    case .keychain: "Unable to access wallet keys"
    case .noWallet: "No wallet is loaded"
    case .signingFailed(let message): "Signing failed: \(message)"
    }
  }
}

// MARK: - Units and byte encoding

enum Units {
  /// Exact integer string of `amount × 10^decimals`, truncating sub-unit dust (e.g. "0.5" ETH → "500000000000000000").
  static func baseUnits(_ amount: Decimal, decimals: Int) -> String {
    var scaled = amount * pow(Decimal(10), decimals)
    var whole = Decimal()
    NSDecimalRound(&whole, &scaled, 0, .down)
    return NSDecimalNumber(decimal: whole).stringValue
  }
}

extension Data {
  /// Minimal big-endian bytes for a non-negative Int.
  static func bigEndianInt(_ value: Int) -> Data {
    bigEndianDecimal(String(Swift.max(0, value)))
  }

  /// Minimal big-endian bytes for a decimal integer string.
  static func bigEndianDecimal(_ decimal: String) -> Data {
    var bytes = [UInt8]() // little-endian during accumulation
    for ch in decimal where ch.isNumber {
      var carry = ch.wholeNumberValue ?? 0
      for i in bytes.indices {
        let cur = UInt32(bytes[i]) * 10 + UInt32(carry)
        bytes[i] = UInt8(cur & 0xFF)
        carry = Int(cur >> 8)
      }
      while carry > 0 {
        bytes.append(UInt8(carry & 0xFF))
        carry >>= 8
      }
    }
    return Data(bytes.reversed())
  }

}
