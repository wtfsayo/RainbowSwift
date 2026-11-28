// Port of src/features/backup/backup.ts
// createBackup (:196-232) and restoreSpecificBackupIntoKeychain (:408-493).
// The encrypted plaintext is RN's {createdAt: ms, secrets: {<RN keychain key>: <JSON string>}}:
//   `wallet_<id>_rainbowSeedPhrase`  -> {"id", "seedphrase", "version": 1}   (walletKeychain.ts:190-205, SEED_PHRASE_VERSION)
//   `<address>_rainbowPrivateKey`    -> {"address", "privateKey": "0x…", "version": 1}   (walletKeychain.ts:92-107)
// This app keeps one secret per account (WalletService), so wallets are read back through the authenticated
// keychain path, mnemonic groups are de-duplicated by phrase, and each derived account also gets its RN private-key
// entry (RN's extractSecretsForWallet includes them). Restore applies mnemonics, then the remaining private keys.
import Foundation
import WalletCore

enum CloudBackupPayloadError: LocalizedError {
  case noWallets
  case malformed
  case unsupported
  case incomplete(restored: Int, total: Int, underlying: Error)

  var errorDescription: String? {
    switch self {
    case .noWallets:
      L.t("back_up.errors.no_keys_found")
    case .malformed:
      L.t("back_up.restore_cloud.error_while_restoring")
    case .unsupported:
      // backup.ts:447-455: PIN-encrypted (`cipher`) Android secrets need the Android keystore PIN flow.
      L.t("back_up.restore_cloud.error_while_restoring") + ": " + "PIN-encrypted backups are not supported on iOS."
    case .incomplete(let restored, let total, let underlying):
      L.t("back_up.restore_cloud.error_while_restoring") + " (\(restored)/\(total)): " + underlying.localizedDescription
    }
  }
}

enum CloudBackupPayload {
  static func eligibleAccounts(_ wallets: [Account], account: Account?) -> [Account] {
    wallets.filter {
      !$0.isReadOnly && $0.ledgerDeviceID == nil &&
      (account == nil || $0.id == account?.id || (account?.groupID != nil && $0.groupID == account?.groupID))
    }
  }

  static let seedPhraseKey = "rainbowSeedPhrase"
  static let privateKeyKey = "rainbowPrivateKey"
  private static let secretVersion = 1

  private struct Schema: Codable {
    let createdAt: Int64
    var secrets: [String: String]
  }

  static func timestamp(_ data: Data) throws -> Int64 {
    guard let payload = try? JSONDecoder().decode(Schema.self, from: data), payload.createdAt >= 0 else {
      throw CloudBackupError.invalidBackup
    }
    return payload.createdAt
  }

  static func merge(_ existing: Data, with incoming: Data, now: Date = Date()) throws -> Data {
    guard var root = try JSONSerialization.jsonObject(with: existing) as? [String: Any],
          var old = try? JSONDecoder().decode(Schema.self, from: existing),
          let new = try? JSONDecoder().decode(Schema.self, from: incoming) else {
      throw CloudBackupError.invalidBackup
    }
    old.secrets.merge(new.secrets) { _, new in new }
    root["secrets"] = old.secrets
    root["updatedAt"] = Int64((now.timeIntervalSince1970 * 1000).rounded())
    return try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys, .withoutEscapingSlashes])
  }

  // MARK: Create

  private struct MnemonicEntry {
    let id: UUID
    let phrase: String
    var indices: Set<Int>
  }

  /// Reads every wallet secret through the authenticated keychain path and serializes RN's {createdAt, secrets}.
  /// Throws (nothing is returned) when any secret cannot be read, so a partial backup is never saved.
  @MainActor
  static func make(app: AppModel, account: Account? = nil, now: Date = Date()) async throws -> Data {
    var entries: [String: MnemonicEntry] = [:]
    var order: [String] = []
    var groupPhrase: [UUID: String] = [:]
    var importedKeys: [UUID: PrivateKey] = [:]

    let accounts = eligibleAccounts(app.wallets, account: account)
    for account in accounts {
      let index = account.derivationIndex ?? 0
      if let groupID = account.groupID, let phraseKey = groupPhrase[groupID] {
        entries[phraseKey]?.indices.insert(index)
        continue
      }
      let wallet = app.walletService.accountWallet(for: account)
      switch try await wallet.authenticatedSecret() {
      case .privateKey(let key):
        guard account.groupID == nil else { throw WalletError.keychain }
        importedKeys[account.id] = key
      case .mnemonic(let phrase):
        let phraseKey = normalizedKey(phrase)
        if entries[phraseKey] == nil {
          order.append(phraseKey)
          entries[phraseKey] = MnemonicEntry(id: account.groupID ?? account.id, phrase: cleaned(phrase), indices: [])
        }
        entries[phraseKey]?.indices.insert(index)
        if let groupID = account.groupID { groupPhrase[groupID] = phraseKey }
      }
    }

    var secrets: [String: String] = [:]
    for phraseKey in order {
      guard let entry = entries[phraseKey],
            let hd = HDWallet(mnemonic: entry.phrase, passphrase: "", check: false) else { throw WalletError.invalidMnemonic }
      let id = "wallet_\(entry.id.uuidString)"
      secrets["\(id)_\(seedPhraseKey)"] = try json(["id": id, "seedphrase": entry.phrase, "version": secretVersion])
      for index in entry.indices.sorted() {
        let key = hd.getKey(coin: .ethereum, derivationPath: WalletService.evmDerivationPath(index: index))
        try addPrivateKey(key, to: &secrets)
      }
    }
    for (walletID, key) in importedKeys {
      let id = "wallet_\(walletID.uuidString)"
      secrets["\(id)_\(seedPhraseKey)"] = try json(["id": id, "seedphrase": "0x" + key.data.hexString, "version": secretVersion])
      try addPrivateKey(key, to: &secrets)
    }
    guard !secrets.isEmpty else { throw CloudBackupPayloadError.noWallets }

    let createdAt = Int64((now.timeIntervalSince1970 * 1000).rounded())
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return try encoder.encode(Schema(createdAt: createdAt, secrets: secrets))
  }

  private static func addPrivateKey(_ key: PrivateKey, to secrets: inout [String: String]) throws {
    let address = CoinType.ethereum.deriveAddress(privateKey: key)
    secrets["\(address)_\(privateKeyKey)"] = try json(["address": address, "privateKey": "0x" + key.data.hexString, "version": secretVersion])
  }

  private static func json(_ object: [String: Any]) throws -> String {
    let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
    guard let string = String(data: data, encoding: .utf8) else { throw CloudBackupPayloadError.malformed }
    return string
  }

  private static func cleaned(_ phrase: String) -> String {
    phrase.split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }

  private static func normalizedKey(_ phrase: String) -> String { cleaned(phrase).lowercased() }

  // MARK: Restore

  struct Parsed {
    struct Mnemonic {
      let phrase: String
    }
    var mnemonics: [Mnemonic] = []
    /// Private keys stored as imported wallet seeds.
    var privateKeys: [String] = []
    var total: Int { mnemonics.count + privateKeys.count }
  }

  /// Validates seed entries before importing.
  static func parse(_ data: Data) throws -> Parsed {
    guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
          let secrets = root["secrets"] as? [String: String] else { throw CloudBackupPayloadError.malformed }

    var phrases: [String: String] = [:]
    var phraseOrder: [String] = []
    var keys: [String: (hex: String, address: String)] = [:]

    func decoded(_ value: String) throws -> [String: Any] {
      // backup.ts:452 classifies PIN-encrypted Android entries by the serialized `cipher` substring.
      if value.contains("cipher") { throw CloudBackupPayloadError.unsupported }
      guard let object = (try? JSONSerialization.jsonObject(with: Data(value.utf8))) as? [String: Any] else {
        throw CloudBackupPayloadError.malformed
      }
      return object
    }

    for name in secrets.keys.sorted() {
      let isSeed = name.hasSuffix(seedPhraseKey)
      guard isSeed, let value = secrets[name] else { continue }
      let object = try decoded(value)
      guard let seed = object["seedphrase"] as? String else { throw CloudBackupPayloadError.malformed }
      let phrase = cleaned(seed)
      if let key = decodePrivateKey(seed) {
        keys[key.address.lowercased()] = key
      } else if phrase.split(separator: " ").count >= 12,
                HDWallet(mnemonic: phrase, passphrase: "", check: false) != nil {
        let key = phrase.lowercased()
        if phrases[key] == nil { phraseOrder.append(key) }
        phrases[key] = phrase
      } else {
        throw CloudBackupPayloadError.malformed
      }
    }

    var parsed = Parsed()
    for phraseKey in phraseOrder {
      guard let phrase = phrases[phraseKey] else { throw CloudBackupPayloadError.malformed }
      parsed.mnemonics.append(Parsed.Mnemonic(phrase: phrase))
    }
    parsed.privateKeys = keys.sorted(by: { $0.key < $1.key }).map { $0.value.hex }
    guard parsed.total > 0 else { throw CloudBackupPayloadError.noWallets }
    return parsed
  }

  private static func decodePrivateKey(_ raw: String) -> (hex: String, address: String)? {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let body = trimmed.hasPrefix("0x") ? String(trimmed.dropFirst(2)) : trimmed
    guard body.utf8.count == 64, let data = Data(hexString: body), let key = PrivateKey(data: data) else { return nil }
    return (data.hexString, CoinType.ethereum.deriveAddress(privateKey: key))
  }

  /// Imports through AppModel (real keychain secrets) and selects the first restored wallet (updateWalletsBackedUpState.ts:47-58).
  /// Throws `.incomplete` if anything fails after some wallets were already imported.
  @MainActor
  static func restore(_ parsed: Parsed, into app: AppModel) async throws -> Int {
    var done = 0
    var first: Account?
    do {
      for mnemonic in parsed.mnemonics {
        try app.importWallet(mnemonic: mnemonic.phrase)
        guard let account = app.account, let groupID = account.groupID else { throw WalletError.keychain }
        first = first ?? account
        guard let hd = HDWallet(mnemonic: mnemonic.phrase, passphrase: "", check: false) else { throw WalletError.invalidMnemonic }
        var index = 1
        var lookup = 0
        while lookup < 2 {
          let key = hd.getKey(coin: .ethereum, derivationPath: WalletService.evmDerivationPath(index: index))
          let address = CoinType.ethereum.deriveAddress(privateKey: key)
          if await hasPreviousTransactions(address) {
            try await app.createAccount(inGroup: groupID, index: index)
            index += 1
          } else {
            lookup += 1
          }
        }
        done += 1
      }
      for hex in parsed.privateKeys {
        guard let data = Data(hexString: hex), let key = PrivateKey(data: data) else { throw WalletError.invalidPrivateKey }
        let address = CoinType.ethereum.deriveAddress(privateKey: key)
        // An existing mnemonic-held account at this address keeps its HD secret; importing the key would replace it.
        if let existing = app.wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame }),
           !existing.isReadOnly, existing.groupID != nil {
          first = first ?? existing
          done += 1
          continue
        }
        try app.importPrivateKey("0x" + hex)
        first = first ?? app.account
        done += 1
      }
    } catch {
      if let first { app.select(first) }
      if done == 0 { throw error }
      throw CloudBackupPayloadError.incomplete(restored: done, total: parsed.total, underlying: error)
    }
    if let first { app.select(first) }
    return done
  }

  // hasPreviousTransactions.ts:4-13 and wallet.ts:557-652.
  private static func hasPreviousTransactions(_ address: String) async -> Bool {
    guard var components = URLComponents(string: "https://aha.rainbow.me/") else { return false }
    components.queryItems = [URLQueryItem(name: "address", value: address)]
    guard let url = components.url else { return false }
    do {
      let (data, response) = try await URLSession.shared.data(from: url)
      guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
            let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let payload = root["data"] as? [String: Any],
            let addresses = payload["addresses"] as? [String: Bool] else { return false }
      return addresses[address.lowercased()] == true
    } catch { return false }
  }
}
