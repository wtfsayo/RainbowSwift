import Foundation
import WalletCore

/// Holds the active signing key: an HD wallet (Rainbow's default EVM path) or an imported private key.
/// Every signer builds an `EthereumSigningInput` without a key and passes it to `sign(_:)`.
final class WalletService {
  static let shared = WalletService()

  /// Rainbow's default EVM derivation path.
  static let evmDerivationPath = "m/44'/60'/0'/0/0"

  private enum Secret {
    case hd(HDWallet)
    case privateKey(PrivateKey)
  }

  private var secret: Secret?

  private init() {}

  // MARK: Lifecycle

  /// Generates a fresh 12-word BIP39 wallet (128 bits of entropy).
  func createWallet() throws {
    guard let wallet = HDWallet(strength: 128, passphrase: "") else { throw WalletError.invalidMnemonic }
    secret = .hd(wallet)
  }

  /// Restores from a recovery phrase (input already sanitized by the caller or not).
  func importWallet(mnemonic: String) throws {
    let cleaned = mnemonic.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard Mnemonic.isValid(mnemonic: cleaned),
          let wallet = HDWallet(mnemonic: cleaned, passphrase: "", check: true)
    else { throw WalletError.invalidMnemonic }
    secret = .hd(wallet)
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
    if case .hd(let wallet) = secret { return wallet.mnemonic }
    return ""
  }

  // MARK: Keys

  func signingKey() throws -> PrivateKey {
    switch secret {
    case .hd(let wallet): wallet.getKey(coin: .ethereum, derivationPath: Self.evmDerivationPath)
    case .privateKey(let key): key
    case nil: throw WalletError.noWallet
    }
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
  case invalidMnemonic, invalidPrivateKey, invalidAddress, noWallet
  case signingFailed(String)

  var errorDescription: String? {
    switch self {
    case .invalidMnemonic: "That backup phrase doesn't look right"
    case .invalidPrivateKey: "That private key doesn't look right"
    case .invalidAddress: "That address doesn't look right"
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
  init?(hexString: String) {
    guard hexString.count.isMultiple(of: 2) else { return nil }
    var bytes = [UInt8]()
    bytes.reserveCapacity(hexString.count / 2)
    var index = hexString.startIndex
    while index < hexString.endIndex {
      let next = hexString.index(index, offsetBy: 2)
      guard let byte = UInt8(hexString[index..<next], radix: 16) else { return nil }
      bytes.append(byte)
      index = next
    }
    self.init(bytes)
  }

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

  var hexString: String { map { String(format: "%02x", $0) }.joined() }
}
