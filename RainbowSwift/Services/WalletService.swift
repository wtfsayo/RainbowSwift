import Foundation
import WalletCore
import Security
import LocalAuthentication

/// Holds the active signing key: an HD wallet (Rainbow's default EVM path) or an imported private key.
/// Every signer builds an `EthereumSigningInput` without a key and passes it to `sign(_:)`.
final class WalletService {
  /// The app's single service. Replaced only by the unit-test bundle principal (no-prompt authenticator, the source's no-passcode branch).
  nonisolated(unsafe) static var shared = WalletService()

  /// Rainbow's default EVM derivation path.
  static let evmDerivationPath = "m/44'/60'/0'/0/0"

  private enum Secret {
    case hd(HDWallet, Int)
    case privateKey(PrivateKey)
  }

  private var secret: Secret?
  private var selectedID: UUID?
  private var selectedIndex = 0
  private var selectedAddress: String?
  private var ledgerDeviceID: UUID?
  private var ledgerPath: String?
  private let authenticate: () async throws -> LAContext?
  var onSecretLoaded: ((UUID, Bool) -> Void)?

  private let keychainService: String

  init(keychainService: String = Bundle.main.bundleIdentifier ?? "RainbowSwift",
       authenticate: @escaping () async throws -> LAContext? = WalletService.authenticateUser) {
    self.keychainService = keychainService
    self.authenticate = authenticate
  }

  /// walletKeychain.ts:46-50,122-131 + react-native-keychain RNKeychainManager.m:482: RN never evaluates a policy up
  /// front; it reads the access-controlled item with the "please authenticate" operation prompt, so the system shows
  /// one prompt only when the item's access control requires it. The returned context carries that prompt into
  /// SecItemCopyMatching (kSecUseAuthenticationContext).
  static func authenticateUser() async throws -> LAContext? {
    let context = LAContext()
    context.localizedReason = L.t("wallet.authenticate.please")
    return context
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
      // keychain.ts:486-501 + RNKeychainManager.m:226-245: private items always carry USER_PRESENCE access control,
      // and saving is rejected when the device cannot evaluate owner authentication (no passcode).
      var authError: NSError?
      guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &authError) else {
        throw authError ?? WalletError.keychain
      }
      var accessError: Unmanaged<CFError>?
      guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .userPresence, &accessError) else {
        throw WalletError.keychain
      }
      attributes[kSecAttrAccessControl as String] = access
      guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else { throw WalletError.keychain }
    } else if status != errSecSuccess {
      throw WalletError.keychain
    }
  }

  func selectSecret(for id: UUID?, index: Int = 0, address: String? = nil,
                    ledgerDeviceID: UUID? = nil, ledgerPath: String? = nil) {
    secret = nil
    selectedID = id
    selectedIndex = index
    selectedAddress = address
    self.ledgerDeviceID = ledgerDeviceID
    self.ledgerPath = ledgerPath
  }

  // ViewWalletDelegations.tsx can revoke a nonselected wallet; isolate its authenticated keychain session.
  func delegationWallet(for account: Account) -> WalletService {
    if selectedID == account.id && selectedIndex == (account.derivationIndex ?? 0)
        && selectedAddress?.caseInsensitiveCompare(account.address) == .orderedSame {
      return self
    }
    let wallet = WalletService(keychainService: keychainService, authenticate: authenticate)
    wallet.selectSecret(for: account.isReadOnly ? nil : account.id, index: account.derivationIndex ?? 0,
                        address: account.address, ledgerDeviceID: account.ledgerDeviceID, ledgerPath: account.ledgerDerivationPath)
    return wallet
  }

  private func loadSelectedSecret(context: LAContext?) async throws {
    if secret != nil { return }
    guard let id = selectedID else { throw WalletError.noWallet }
    let index = selectedIndex
    let service = keychainService
    let loaded: Secret = try await Task.detached {
      var query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: service,
        kSecAttrAccount as String: id.uuidString,
        kSecReturnData as String: true,
        kSecMatchLimit as String: kSecMatchLimitOne,
      ]
      if let context { query[kSecUseAuthenticationContext as String] = context }
      var result: CFTypeRef?
      guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
            let data = result as? Data, let payload = String(data: data, encoding: .utf8) else { throw WalletError.keychain }
      if payload.hasPrefix("mnemonic:"),
         let wallet = HDWallet(mnemonic: String(payload.dropFirst("mnemonic:".count)), passphrase: "", check: false) {
        return .hd(wallet, index)
      }
      if payload.hasPrefix("privateKey:") {
        let body = String(payload.dropFirst("privateKey:".count))
        guard let data = Data(hexString: body), let key = PrivateKey(data: data) else { throw WalletError.invalidPrivateKey }
        return .privateKey(key)
      }
      throw WalletError.noWallet
    }.value
    guard selectedID == id, selectedIndex == index else { throw WalletError.noWallet }
    secret = loaded
    let isHD: Bool
    if case .hd = loaded { isHD = true } else { isHD = false }
    if let onSecretLoaded { DispatchQueue.main.async { onSecretLoaded(id, isHD) } }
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

  /// RN walletKeychain.ts:352-380 checkWalletsDamagedState (iOS checks key existence): a keychain wallet is damaged when
  /// passcode authentication is unavailable or its first account's secret (the group root) is missing; a failed lookup
  /// counts as missing. Damage applies to every account in the group.
  func isDamaged(_ account: Account) -> Bool {
    guard !account.isReadOnly, account.ledgerDeviceID == nil else { return false }
    guard LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
    return (try? hasSecret(for: account.groupID ?? account.id)) != true
  }

  // MARK: Lifecycle

  /// Generates a fresh 12-word BIP39 wallet (128 bits of entropy).
  func createWallet() throws {
    guard let wallet = HDWallet(strength: 128, passphrase: "") else { throw WalletError.invalidMnemonic }
    selectedID = nil
    selectedAddress = nil
    ledgerDeviceID = nil
    ledgerPath = nil
    secret = .hd(wallet, 0)
  }

  /// utils/wallet.ts:82-101 + walletDerivation.ts:41-51: once past the import sheet's checksum validation
  /// (validators.ts:15-17), RN derives any non-key/non-address seed as a bip39 HD wallet without re-checking the
  /// checksum (e2e utils/ImportSecretPhrase.yaml imports such a phrase).
  func importWallet(mnemonic: String) throws {
    let cleaned = mnemonic.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard !cleaned.isEmpty, let wallet = HDWallet(mnemonic: cleaned, passphrase: "", check: false)
    else { throw WalletError.invalidMnemonic }
    selectedID = nil
    selectedAddress = nil
    ledgerDeviceID = nil
    ledgerPath = nil
    secret = .hd(wallet, 0)
  }

  /// Restores from a raw secp256k1 private key (hex, with or without 0x).
  func importPrivateKey(hex: String) throws {
    let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    let body = trimmed.hasPrefix("0x") ? String(trimmed.dropFirst(2)) : trimmed
    guard let data = Data(hexString: body), let key = PrivateKey(data: data) else { throw WalletError.invalidPrivateKey }
    selectedID = nil
    selectedAddress = nil
    ledgerDeviceID = nil
    ledgerPath = nil
    secret = .privateKey(key)
  }

  enum PendingSecret: Sendable {
    case create
    case mnemonic(String)
    case privateKey(String)
  }

  struct PreparedSecret: Sendable {
    let source: PendingSecret
    let address: String
    let hasMnemonic: Bool
  }

  func prepareSecret(_ source: PendingSecret) async throws -> PreparedSecret {
    let service = keychainService
    return try await Task.detached {
      let wallet = WalletService(keychainService: service)
      let preparedSource: PendingSecret
      switch source {
      case .create:
        try wallet.createWallet()
        guard case .hd(let hd, _) = wallet.secret else { throw WalletError.noWallet }
        preparedSource = .mnemonic(hd.mnemonic)
      case .mnemonic(let phrase):
        try wallet.importWallet(mnemonic: phrase)
        preparedSource = source
      case .privateKey(let key):
        try wallet.importPrivateKey(hex: key)
        preparedSource = source
      }
      return PreparedSecret(source: preparedSource, address: try wallet.ethereumAddress(), hasMnemonic: wallet.hasMnemonic)
    }.value
  }

  func savePreparedSecret(_ prepared: PreparedSecret, for id: UUID) async throws {
    let service = keychainService
    try await Task.detached {
      let wallet = WalletService(keychainService: service)
      switch prepared.source {
      case .create: throw WalletError.noWallet
      case .mnemonic(let phrase): try wallet.importWallet(mnemonic: phrase)
      case .privateKey(let key): try wallet.importPrivateKey(hex: key)
      }
      try wallet.saveSelectedSecret(for: id)
    }.value
  }

  func clear() {
    secret = nil
    selectedID = nil
    selectedAddress = nil
    ledgerDeviceID = nil
    ledgerPath = nil
  }

  var hasMnemonic: Bool {
    if case .hd = secret { return true }
    return false
  }

  func authenticatedMnemonic() async throws -> String {
    let id = selectedID
    let index = selectedIndex
    let context = try await authenticate()
    guard selectedID == id, selectedIndex == index else { throw WalletError.noWallet }
    defer { if id != nil && selectedID == id && selectedIndex == index { secret = nil } }
    try await loadSelectedSecret(context: context)
    try validateSelectedAddress()
    guard case .hd(let wallet, _) = secret else { return "" }
    return wallet.mnemonic
  }

  // MARK: Keys

  func signingKey() async throws -> PrivateKey {
    guard ledgerDeviceID == nil else { throw WalletError.noWallet }
    let id = selectedID
    let index = selectedIndex
    let context = try await authenticate()
    guard selectedID == id, selectedIndex == index else { throw WalletError.noWallet }
    defer { if id != nil && selectedID == id && selectedIndex == index { secret = nil } }
    try await loadSelectedSecret(context: context)
    try validateSelectedAddress()
    return try unprotectedSigningKey()
  }

  private func validateSelectedAddress() throws {
    guard let selectedAddress else { return }
    let address = CoinType.ethereum.deriveAddress(privateKey: try unprotectedSigningKey())
    guard address.caseInsensitiveCompare(selectedAddress) == .orderedSame else { throw WalletError.invalidAddress }
  }

  private func unprotectedSigningKey() throws -> PrivateKey {
    switch secret {
    case .hd(let wallet, let index): wallet.getKey(coin: .ethereum, derivationPath: "m/44'/60'/0'/0/\(index)")
    case .privateKey(let key): key
    case nil: throw WalletError.noWallet
    }
  }

  func deriveAccount(groupID: UUID, index: Int) async throws -> String {
    guard index >= 0 else { throw WalletError.noWallet }
    selectSecret(for: groupID, index: index)
    let context = try await authenticate()
    try await loadSelectedSecret(context: context)
    guard case .hd = secret else { throw WalletError.noWallet }
    return try ethereumAddress()
  }

  /// EIP-55 address of the active key.
  func ethereumAddress() throws -> String {
    if let selectedAddress { return selectedAddress }
    return CoinType.ethereum.deriveAddress(privateKey: try unprotectedSigningKey())
  }

  // MARK: Signing

  /// Signs a fully built input with the active key. Returns the raw transaction hex (no 0x).
  @MainActor
  func sign(_ input: EthereumSigningInput) async throws -> String {
    if ledgerDeviceID != nil {
      return try await withLedger { ledger in
        let transaction = try LedgerTransaction(input)
        let signature = try await ledger.signTransaction(transaction)
        return try transaction.signed(signature).hexString
      }
    }
    return try await sign(input, with: signingKey())
  }

  @MainActor
  func signDelegationCall(_ input: EthereumSigningInput, account: String) async throws -> String {
    try await sign(input, with: delegationKey(for: account))
  }

  private func sign(_ input: EthereumSigningInput, with key: PrivateKey) throws -> String {
    var keyed = input
    keyed.privateKey = key.data
    let output: EthereumSigningOutput = AnySigner.sign(input: keyed, coin: .ethereum)
    guard output.error == .ok else { throw WalletError.signingFailed(output.errorMessage) }
    return output.encoded.hexString
  }

  // Port of @rainbow-me/sdk dist/index.js:11558-11623 and EIP-7702 authorization signing.
  struct Authorization: Codable {
    let address: String
    let chainId: Int
    let nonce: Int
    let yParity: UInt8
    let r: String
    let s: String
  }

  @MainActor
  func signAuthorization(account: String, chainId: Int, contract: String, nonce: Int) async throws -> Authorization {
    guard ledgerDeviceID == nil else { throw WalletError.signingFailed("EIP-7702 is not supported for hardware wallets") }
    guard chainId >= 0, nonce >= 0, AddressValidation.isValidAddress(account),
          AddressValidation.isValidAddress(contract), let address = Data(hexString: String(contract.dropFirst(2))) else {
      throw WalletError.invalidAddress
    }
    let key = try await delegationKey(for: account)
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
  private func delegationKey(for account: String) async throws -> PrivateKey {
    guard canSignDelegation(account: account) else { throw WalletError.invalidAddress }
    let key = try await signingKey()
    guard CoinType.ethereum.deriveAddress(privateKey: key).caseInsensitiveCompare(account) == .orderedSame else { throw WalletError.invalidAddress }
    return key
  }

  @MainActor
  func signRelayMessage(_ message: Data, account: String) async throws -> String {
    return try await DappMessageSigner.personal(message, key: delegationKey(for: account))
  }

  @MainActor
  func signRelayTypedData(_ json: String, account: String) async throws -> String {
    try await DappMessageSigner.typedData(json, key: delegationKey(for: account))
  }

  func canSignDelegation(account: String) -> Bool {
    ledgerDeviceID == nil && (selectedID != nil || secret != nil) &&
      (try? ethereumAddress().caseInsensitiveCompare(account)) == .orderedSame
  }

  @MainActor
  func signDelegationTransaction(_ transaction: DelegationTransaction) async throws -> String {
    let key = try await delegationKey(for: transaction.account)
    let encoded = try transaction.fields()
    let unsigned = Data([0x04]) + DelegationTransaction.list(encoded)
    guard let signature = key.sign(digest: Hash.keccak256(data: unsigned), curve: .secp256k1),
          signature.count == 65, signature[64] <= 1 else { throw WalletError.signingFailed("Invalid transaction signature") }
    return transaction.signed(fields: encoded, signature: signature).hexString
  }

  @MainActor
  func signPersonalMessage(_ message: Data) async throws -> String {
    guard ledgerDeviceID != nil else {
      return try await DappMessageSigner.personal(message, key: signingKey())
    }
    return try await withLedger { ledger in
      try self.joinedLedgerSignature(await ledger.signPersonalMessage(message))
    }
  }

  @MainActor
  func signPersonalMessageAfterLedgerConnection(_ prepare: () throws -> Data) async throws -> String {
    try await withLedger { ledger in
      let message = try prepare()
      return try self.joinedLedgerSignature(await ledger.signPersonalMessage(message))
    }
  }

  @MainActor
  func signTypedData(_ json: String) async throws -> String {
    guard ledgerDeviceID != nil else {
      return try await DappMessageSigner.typedData(json, key: signingKey())
    }
    let (domain, message) = try LedgerTypedData.hashes(json)
    return try await withLedger { ledger in
      try self.joinedLedgerSignature(await ledger.signEIP712HashedMessage(domain: domain, message: message))
    }
  }

  @MainActor
  private func withLedger<T>(_ operation: (LedgerEthereum) async throws -> T) async throws -> T {
    guard !LedgerSigningState.shared.presented else { throw LedgerError.busy }
    let accountID = selectedID
    LedgerSigningState.shared.begin()
    defer { LedgerSigningState.shared.finish() }
    while true {
      guard LedgerSigningState.shared.presented else { throw LedgerError.disconnected }
      do {
        let ledger = try await selectedLedger()
        LedgerSigningState.shared.ready()
        let result = try await operation(ledger)
        guard selectedID == accountID else { throw WalletError.noWallet }
        return result
      } catch LedgerError.status(0x6985) {
        guard await LedgerSigningState.shared.waitForRetry() else { throw LedgerError.status(0x6985) }
      } catch LedgerError.status(0x6a80) {
        LedgerSigningState.shared.phase = .blindSigning
        throw LedgerError.status(0x6a80)
      } catch LedgerError.status(0x6511) {
        LedgerSigningState.shared.phase = .openApp
        try await Task.sleep(nanoseconds: 1_000_000_000)
      } catch LedgerError.status(0x6b0c) {
        LedgerSigningState.shared.phase = .unlock
        try await Task.sleep(nanoseconds: 1_000_000_000)
      } catch LedgerError.disconnected {
        guard LedgerSigningState.shared.presented, selectedID == accountID else { throw LedgerError.disconnected }
        LedgerSigningState.shared.phase = .connecting
        try await Task.sleep(nanoseconds: 3_000_000_000)
      } catch where LedgerBluetooth.shared.state == .failed {
        guard LedgerSigningState.shared.presented, selectedID == accountID else { throw error }
        LedgerSigningState.shared.phase = .connecting
        try await Task.sleep(nanoseconds: 3_000_000_000)
      } catch {
        throw error
      }
    }
  }

  @MainActor
  private func selectedLedger() async throws -> LedgerEthereum {
    guard let id = ledgerDeviceID, let path = ledgerPath, let expectedAddress = selectedAddress else {
      throw WalletError.noWallet
    }
    try await LedgerBluetooth.shared.connect(deviceID: id)
    guard ledgerDeviceID == id, ledgerPath == path, selectedAddress == expectedAddress else { throw WalletError.noWallet }
    let ledger = LedgerEthereum(path: path)
    let address = try await ledger.address()
    guard ledgerDeviceID == id, ledgerPath == path, selectedAddress == expectedAddress,
          address.caseInsensitiveCompare(expectedAddress) == .orderedSame else { throw WalletError.invalidAddress }
    return ledger
  }

  private func joinedLedgerSignature(_ signature: LedgerSignature) throws -> String {
    let v = signature.v < 27 ? signature.v + 27 : signature.v
    guard v == 27 || v == 28 else { throw LedgerError.invalidData }
    return "0x" + (signature.r + signature.s + Data([v])).hexString
  }
}

// MARK: - Errors

enum WalletError: LocalizedError {
  case invalidMnemonic, invalidPrivateKey, invalidAddress, noWallet, keychain, authenticationFailed
  case signingFailed(String)

  var errorDescription: String? {
    switch self {
    case .invalidMnemonic: "That backup phrase doesn't look right"
    case .invalidPrivateKey: "That private key doesn't look right"
    case .invalidAddress: "That address doesn't look right"
    case .keychain: "Unable to access wallet keys"
    case .authenticationFailed: "Unable to authenticate"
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
