// Port of src/helpers/signingWallet.ts:15-96 and src/features/local-auth/keychain.ts:83-85.
import Foundation
import Security
import WalletCore

actor SigningWallet {
  static let shared = SigningWallet()
  private let service = (Bundle.main.bundleIdentifier ?? "RainbowSwift") + ".preferences.signing"

  private enum Failure: Error { case keychain(OSStatus), invalidData, unavailableWallet }

  private func load(_ name: String) throws -> Data? {
    let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service, kSecAttrAccount as String: name,
      kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let data = result as? Data else { throw Failure.keychain(status) }
    return data
  }

  private func save(_ data: Data, name: String) throws {
    let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service, kSecAttrAccount as String: name]
    let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    if status == errSecItemNotFound {
      var attributes = query
      attributes[kSecValueData as String] = data
      attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      let added = SecItemAdd(attributes as CFDictionary, nil)
      guard added == errSecSuccess else { throw Failure.keychain(added) }
    } else if status != errSecSuccess { throw Failure.keychain(status) }
  }

  // RN encrypts these keychain values with RAINBOW_MASTER_KEY before storing them.
  // This port keeps a per-install encryption key in the same device-only keychain.
  private func encryptionKey() throws -> String {
    if let data = try load("encryptionKey"), let value = String(data: data, encoding: .utf8) { return value }
    var bytes = Data(count: 32)
    let status = bytes.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
    guard status == errSecSuccess else { throw Failure.keychain(status) }
    let value = bytes.base64EncodedString()
    try save(Data(value.utf8), name: "encryptionKey")
    return value
  }

  private func encryptedSave(_ value: String, name: String) throws {
    let encrypted = try RainbowBackupCipher.encrypt(Data(value.utf8), password: encryptionKey())
    try save(encrypted, name: name)
  }

  private func encryptedLoad(_ name: String) throws -> String? {
    guard let data = try load(name) else { return nil }
    let decrypted = try RainbowBackupCipher.decrypt(data, password: encryptionKey())
    guard let result = String(data: decrypted, encoding: .utf8) else { throw Failure.invalidData }
    return result
  }

  private func key() throws -> PrivateKey {
    if let hex = try encryptedLoad("signingWallet") {
      guard let bytes = Data(hexString: hex), let key = PrivateKey(data: bytes) else { throw Failure.invalidData }
      return key
    }
    guard let wallet = HDWallet(strength: 128, passphrase: "") else { throw Failure.invalidData }
    let key = wallet.getKey(coin: .ethereum, derivationPath: "m/44'/60'/0'/0/0")
    try encryptedSave("0x" + key.data.hexString, name: "signingWallet")
    try save(Data(CoinType.ethereum.deriveAddress(privateKey: key).utf8), name: "signingWalletAddress")
    return key
  }

  private func verifies(_ signature: String, message: String, address: String) -> Bool {
    guard signature.hasPrefix("0x"), var bytes = Data(hexString: signature), bytes.count == 65 else { return false }
    if bytes[64] == 27 || bytes[64] == 28 { bytes[64] -= 27 }
    let messageData = Data(message.utf8)
    let digest = Hash.keccak256(data: Data("\u{19}Ethereum Signed Message:\n\(messageData.count)".utf8) + messageData)
    guard bytes[64] <= 1, let publicKey = PublicKey.recover(signature: bytes, message: digest) else { return false }
    let uncompressed = publicKey.uncompressed.data
    guard uncompressed.count == 65 else { return false }
    let recovered = "0x" + Hash.keccak256(data: Data(uncompressed.dropFirst())).suffix(20).hexString
    return recovered.caseInsensitiveCompare(address) == .orderedSame
  }

  func signature(for address: String) async throws -> String {
    let signingAddress = CoinType.ethereum.deriveAddress(privateKey: try key())
    if let cached = try? encryptedLoad("signature_\(address)"),
       verifies(cached, message: signingAddress, address: address) { return cached }
    Log.debug("[signingWallet]: Creating a signature")
    let signature = try await Self.signWithUserWallet(address: address, message: signingAddress)
    guard verifies(signature, message: signingAddress, address: address) else { throw Failure.invalidData }
    try encryptedSave(signature, name: "signature_\(address)")
    Log.debug("[signingWallet]: Saved a new signature for signing wallet.")
    return signature
  }

  @MainActor
  private static func signWithUserWallet(address: String, message: String) async throws -> String {
    guard let data = UserDefaults.standard.data(forKey: "wallets"),
          let accounts = try? JSONDecoder().decode([Account].self, from: data),
          let account = accounts.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame && !$0.isReadOnly })
    else { throw Failure.unavailableWallet }
    let wallet = WalletService.shared.delegationWallet(for: account)
    guard try wallet.ethereumAddress().caseInsensitiveCompare(address) == .orderedSame else { throw Failure.unavailableWallet }
    return try await wallet.signPersonalMessage(Data(message.utf8))
  }

  func sign(_ message: String) throws -> String {
    Log.debug("[signingWallet]: Signing with a signing wallet.")
    return try DappMessageSigner.personal(Data(message.utf8), key: key())
  }
}
