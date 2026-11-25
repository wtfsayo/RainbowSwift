import Foundation
import WalletCore

// MARK: - Real crypto via TrustWalletCore
// BIP39 mnemonic generation, EVM derivation, and EIP-155 legacy signing.

final class WalletService {
  static let shared = WalletService()

  private(set) var wallet: HDWallet?

  /// Rainbow's default EVM derivation path.
  static let evmDerivationPath = "m/44'/60'/0'/0/0"

  private init() {}

  // MARK: Lifecycle

  /// Generates a fresh 12-word BIP39 mnemonic (128 bits entropy).
  @discardableResult
  func createWallet() throws -> HDWallet {
    guard let wallet = HDWallet(strength: 128, passphrase: "") else { throw WalletError.invalidMnemonic }
    self.wallet = wallet
    return wallet
  }

  /// Restores a wallet from an existing mnemonic.
  @discardableResult
  func importWallet(mnemonic: String) throws -> HDWallet {
    let cleaned = mnemonic.trimmingCharacters(in: .whitespacesAndNewlines)
      .split(separator: " ").joined(separator: " ")
    guard Mnemonic.isValid(mnemonic: cleaned) else { throw WalletError.invalidMnemonic }
    guard let wallet = HDWallet(mnemonic: cleaned, passphrase: "", check: true) else { throw WalletError.invalidMnemonic }
    self.wallet = wallet
    return wallet
  }

  func clear() {
    wallet = nil
  }

  /// The current wallet's 12-word backup phrase.
  var mnemonic: String { wallet?.mnemonic ?? "" }

  // MARK: Derivation

  func ethereumAddress(wallet: HDWallet? = nil) throws -> String {
    let w = try wallet ?? requiredWallet()
    let key = w.getKey(coin: .ethereum, derivationPath: Self.evmDerivationPath)
    return CoinType.ethereum.deriveAddress(privateKey: key)
  }

  // MARK: Signing (native ETH transfer, EIP-155 legacy)

  /// Builds and signs a native ETH transfer. Returns raw tx hex (no 0x).
  func signEthTransfer(
    toAddress: String,
    amountEther: Double,
    gasPriceGwei: Double,
    gasLimit: Int = 21_000,
    nonce: Int,
    chainId: Int
  ) throws -> String {
    let w = try requiredWallet()
    guard
      let toAny = AnyAddress(string: toAddress, coin: .ethereum),
      let amountWei = amountEther.weiString(power: 18),
      let gasWei = gasPriceGwei.weiString(power: 9)
    else { throw WalletError.derivationFailed }

    let key = w.getKey(coin: .ethereum, derivationPath: Self.evmDerivationPath)

    let input = EthereumSigningInput.with {
      $0.chainID = Data.bigEndianInt(chainId)
      $0.nonce = Data.bigEndianInt(nonce)
      $0.gasPrice = Data.bigEndianDecimal(gasWei)
      $0.gasLimit = Data.bigEndianInt(gasLimit)
      $0.toAddress = toAny.description
      $0.txMode = .legacy
      $0.privateKey = key.data
      $0.transaction = TW_Ethereum_Proto_Transaction.with {
        $0.transfer = TW_Ethereum_Proto_Transaction.Transfer.with {
          $0.amount = Data.bigEndianDecimal(amountWei)
        }
      }
    }

    let output: EthereumSigningOutput = AnySigner.sign(input: input, coin: .ethereum)
    return output.encoded.hexString
  }

  private func requiredWallet() throws -> HDWallet {
    guard let wallet else { throw WalletError.noWallet }
    return wallet
  }
}

// MARK: - Errors

enum WalletError: LocalizedError {
  case invalidMnemonic, derivationFailed, noWallet

  var errorDescription: String? {
    switch self {
    case .invalidMnemonic: "That backup phrase doesn't look right"
    case .derivationFailed: "Could not derive the account"
    case .noWallet: "No wallet is loaded"
    }
  }
}

// MARK: - Decimal → big-endian bytes

private extension Double {
  /// value * 10^power as a decimal integer string (no floating-point drift).
  func weiString(power: Int) -> String? {
    guard isFinite, self >= 0 else { return nil }
    let text = String(format: "%.\(power)f", self)
    let parts = text.split(separator: ".")
    let intPart = parts.isEmpty ? "0" : String(parts[0])
    let frac = parts.count > 1 ? String(parts[1]) : ""
    let digits = Array(intPart + frac)
    let trimmed = digits.drop { $0 == "0" }
    return trimmed.isEmpty ? "0" : String(trimmed)
  }
}

extension Data {
  /// Minimal big-endian two's-complement bytes for a non-negative Int.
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
