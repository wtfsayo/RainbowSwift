import Foundation
import WalletCore

extension CloudBackupService {
  @MainActor
  static func createBackup(app: AppModel, account: Account?, password: String, addToCurrentBackup: Bool = true) async throws {
    let date = Date()
    let accounts = CloudBackupPayload.eligibleAccounts(app.wallets, account: account)
    let data = try await CloudBackupPayload.make(wallets: app.wallets, walletService: app.walletService, account: account, now: date)
    let existing = account != nil && addToCurrentBackup
      ? try await Task.detached { try list().first }.value : nil
    let file: CloudBackupFile
    if account != nil, addToCurrentBackup, let existing {
      try await Task.detached { try addWallet(data, password: password, to: existing) }.value
      file = existing
    } else {
      file = try await Task.detached { try save(data, password: password) }.value
    }
    try LocalBackupPassword.save(password)
    app.markBackedUp(Set(accounts.map(\.id)), type: .cloud, date: file.date, file: file.name)
    BackupsStore.backupProvider = .cloud
  }
}

extension CloudBackupPayload {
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
