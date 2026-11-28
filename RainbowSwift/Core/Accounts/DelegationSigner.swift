import Foundation
import WalletCore

struct DelegationSigner {
  let wallet: WalletService

  // @rainbow-me/sdk dist/index.js:11558-11623 and EIP-7702 authorization signing.
  struct Authorization: Codable {
    let address: String
    let chainId: Int
    let nonce: Int
    let yParity: UInt8
    let r: String
    let s: String
  }

  func canSign(account: String) -> Bool {
    wallet.hasSoftwareSigningSecret && (try? wallet.ethereumAddress().caseInsensitiveCompare(account)) == .orderedSame
  }

  @MainActor
  private func key(for account: String) async throws -> PrivateKey {
    guard canSign(account: account) else { throw WalletError.invalidAddress }
    let key = try await wallet.signingKey()
    guard CoinType.ethereum.deriveAddress(privateKey: key).caseInsensitiveCompare(account) == .orderedSame else { throw WalletError.invalidAddress }
    return key
  }

  @MainActor
  func signCall(_ input: EthereumSigningInput, account: String) async throws -> String {
    try await EthereumTransactionSigner.sign(input, with: key(for: account))
  }

  @MainActor
  func signAuthorization(account: String, chainId: Int, contract: String, nonce: Int) async throws -> Authorization {
    guard !wallet.isHardwareWallet else { throw WalletError.signingFailed("EIP-7702 is not supported for hardware wallets") }
    guard chainId >= 0, nonce >= 0, AddressValidation.isValidAddress(account),
          AddressValidation.isValidAddress(contract), let address = Data(hexString: String(contract.dropFirst(2))) else {
      throw WalletError.invalidAddress
    }
    let key = try await key(for: account)
    func rlp(_ bytes: Data) -> Data {
      if bytes.count == 1, let first = bytes.first, first < 0x80 { return bytes }
      return Data([0x80 + UInt8(bytes.count)]) + bytes
    }
    let payload = rlp(Data.bigEndianInt(chainId)) + rlp(address) + rlp(Data.bigEndianInt(nonce))
    let digest = Hash.keccak256(data: Data([0x05, 0xc0 + UInt8(payload.count)]) + payload)
    guard let signature = key.sign(digest: digest, curve: .secp256k1), signature.count == 65, signature[64] <= 1 else {
      throw WalletError.signingFailed("Invalid authorization signature")
    }
    return Authorization(address: contract, chainId: chainId, nonce: nonce, yParity: signature[64],
                         r: "0x" + signature.prefix(32).hexString, s: "0x" + signature.dropFirst(32).prefix(32).hexString)
  }

  @MainActor
  func signMessage(_ message: Data, account: String) async throws -> String {
    try await DappMessageSigner.personal(message, key: key(for: account))
  }

  @MainActor
  func signTypedData(_ json: String, account: String) async throws -> String {
    try await DappMessageSigner.typedData(json, key: key(for: account))
  }

  @MainActor
  func signTransaction(_ transaction: DelegationTransaction) async throws -> String {
    let key = try await key(for: transaction.account)
    let encoded = try transaction.fields()
    let unsigned = Data([0x04]) + DelegationTransaction.list(encoded)
    guard let signature = key.sign(digest: Hash.keccak256(data: unsigned), curve: .secp256k1),
          signature.count == 65, signature[64] <= 1 else { throw WalletError.signingFailed("Invalid transaction signature") }
    return transaction.signed(fields: encoded, signature: signature).hexString
  }
}
