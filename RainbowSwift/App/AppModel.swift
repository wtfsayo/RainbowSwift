import Foundation
import CryptoKit
import UIKit
import SwiftUI
import WalletCore

/// Rainbow account profile: label/ens/colorIndex/emoji as stored by initializeWalletProfilePreference.
struct Account: Identifiable, Hashable, Codable {
  let id: UUID
  var label: String?
  var ens: String?
  var address: String
  var colorIndex: Int
  var emoji: String
  var avatarURL: URL?
  /// Watched address with no keys (EthereumWalletType.readOnly).
  var isReadOnly: Bool
  var groupID: UUID?
  var derivationIndex: Int?
  var groupName: String?
  var ledgerDeviceID: UUID?
  var ledgerDerivationPath: String?
  var backedUp: Bool?
  var backupType: String?
  var imported: Bool?
  var backupDate: Date?
  var backupFile: String?

  init(address: String, label: String? = nil, ens: String? = nil, isReadOnly: Bool = false) {
    self.id = UUID()
    self.address = address
    self.label = label
    self.ens = ens
    self.isReadOnly = isReadOnly
    self.colorIndex = AccountProfile.addressHashedColorIndex(address)
    self.emoji = AccountProfile.addressHashedEmoji(address)
  }

  /// `useAccountAccentColor().accentColor` — avatarBackgrounds[accountColor].
  /// Dark-mode highContrastAccentColor is identical for every avatar color (verified with chroma-js 2.1.0).
  var accentColor: Color { RColor.avatarPalette[colorIndex % RColor.avatarPalette.count] }

  /// ProfileNameRow name.
  var displayName: String { AccountProfile.displayName(address: address, label: label, ens: ens) }
}

enum AccountStorage {
  nonisolated static func accounts(defaults: UserDefaults = .standard) -> [Account] {
    guard let data = Preference<Data?>.wallets.value(in: defaults) else { return [] }
    return (try? JSONDecoder().decode([Account].self, from: data)) ?? []
  }

  nonisolated static func selectedAccount(defaults: UserDefaults = .standard) -> Account? {
    selectedAccount(in: accounts(defaults: defaults), defaults: defaults)
  }

  nonisolated static func selectedAccount(in accounts: [Account], defaults: UserDefaults = .standard) -> Account? {
    let id = Preference<String?>.selectedAccountID.value(in: defaults).flatMap(UUID.init(uuidString:))
    return accounts.first { $0.id == id } ?? accounts.first
  }
}

// MARK: - App model

@Observable
final class AppModel {
  var account: Account? {
    didSet {
      if oldValue?.id != account?.id || oldValue?.avatarURL != account?.avatarURL {
        imageAccentColor = nil
      }
      if oldValue?.id != account?.id {
        userAssets = account.flatMap { WalletDataCache.load([WalletAsset].self, name: "assets", address: $0.address, currency: NativeCurrency.selected.code, version: 2) }
        userAssetsLoading = userAssets == nil
      }
      if let account, let index = wallets.firstIndex(where: { $0.id == account.id }) {
        wallets[index] = account
        persist()
      }
    }
  }
  private(set) var wallets: [Account] = []
  private(set) var selectedAccountID: UUID?
  var userAssets: [WalletAsset]?
  var userAssetsLoading = true
  var nftRefreshRequest = 0
  var dismissModalsToWallet = 0
  private var imageAccentColor: Color?

  /// useAccountAccentColor.ts:14-25: image-derived accent takes precedence over the avatar palette.
  var accentColor: Color {
    guard let account else { return RColor.blue }
    return account.avatarURL == nil ? account.accentColor : (imageAccentColor ?? RColor.blue)
  }

  @MainActor
  func loadAccountAccent() async {
    guard let account, let url = account.avatarURL else { return }
    let color = await AssetColor.persistentDominantColor(imageURL: url, measuredURL: Self.dominantColorImageURL(url))
    guard !Task.isCancelled, self.account?.id == account.id, self.account?.avatarURL == url else { return }
    imageAccentColor = color
  }

  // imgix.ts:61-80,125-134: sign the external URL at 40 layout points, or use it unchanged without configuration.
  private static func dominantColorImageURL(_ url: URL) -> URL {
    let environment = ProcessInfo.processInfo.environment
    guard let domain = environment["IMGIX_DOMAIN"], !domain.isEmpty,
          let token = environment["IMGIX_TOKEN"], !token.isEmpty,
          url.host != nil else { return url }
    let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
    guard let encoded = url.absoluteString.addingPercentEncoding(withAllowedCharacters: allowed) else { return url }
    let width = Int((40 * UIScreen.main.scale).rounded())
    let path = "/\(encoded)?w=\(width)"
    let signature = Insecure.MD5.hash(data: Data((token + path).utf8))
      .map { String(format: "%02x", $0) }.joined()
    return URL(string: "https://\(domain)\(path)&s=\(signature)") ?? url
  }

  /// Native-asset price on `chainId` from the loaded wallet assets (gas fee fiat estimates); nil when not held/loaded.
  func nativeAssetPrice(chainId: Int = 1) -> Double? {
    userAssets?.first { $0.chainId == chainId && $0.isNativeAsset }?.priceUSD
  }

  private let assetStore = UserAssetsStore()
  let walletService: WalletService
  private let defaults: UserDefaults

  var onboardingComplete = false

  init(defaults: UserDefaults = .standard, walletService: WalletService = .shared) {
    self.defaults = defaults
    self.walletService = walletService
    wallets = AccountStorage.accounts(defaults: defaults)
    let selected = AccountStorage.selectedAccount(in: wallets, defaults: defaults)
    selectedAccountID = selected?.id
    account = selected
    userAssets = selected.flatMap { WalletDataCache.load([WalletAsset].self, name: "assets", address: $0.address, currency: NativeCurrency.selected.code, version: 2) }
    userAssetsLoading = userAssets == nil
    walletService.selectSecret(for: selected?.isReadOnly == false ? selected?.id : nil, index: selected?.derivationIndex ?? 0, address: selected?.address, ledgerDeviceID: selected?.ledgerDeviceID, ledgerPath: selected?.ledgerDerivationPath)
    onboardingComplete = selected != nil
    walletService.onSecretLoaded = { [weak self] id, isHD in
      guard isHD, let self,
            let index = self.wallets.firstIndex(where: { $0.id == id && $0.groupID == nil }) else { return }
      self.wallets[index].groupID = id
      self.wallets[index].derivationIndex = 0
      if self.account?.id == id { self.account = self.wallets[index] }
      self.persist()
    }
  }

  private func persist() {
    if let data = try? JSONEncoder().encode(wallets) { Preference<Data?>.wallets.set(data, in: defaults) }
    Preference<String?>.selectedAccountID.set(selectedAccountID?.uuidString, in: defaults)
  }

  func select(_ wallet: Account) {
    guard let stored = wallets.first(where: { $0.id == wallet.id }) else { return }
    selectedAccountID = stored.id
    walletService.selectSecret(for: stored.isReadOnly ? nil : stored.id, index: stored.derivationIndex ?? 0, address: stored.address, ledgerDeviceID: stored.ledgerDeviceID, ledgerPath: stored.ledgerDerivationPath)
    account = stored
    persist()
  }

  func remove(_ wallet: Account) throws {
    guard wallets.contains(where: { $0.id == wallet.id }) else { return }
    if wallet.ledgerDeviceID == nil {
      if !wallet.isReadOnly && wallet.groupID != wallet.id { try walletService.removeSecret(for: wallet.id) }
      if let groupID = wallet.groupID, !wallets.contains(where: { $0.id != wallet.id && $0.groupID == groupID }) {
        try walletService.removeSecret(for: groupID)
      } else if !wallet.isReadOnly && wallet.groupID == nil {
        try walletService.removeSecret(for: wallet.id)
      }
    }
    wallets.removeAll { $0.id == wallet.id }
    if !wallets.contains(where: { $0.address.caseInsensitiveCompare(wallet.address) == .orderedSame }) {
      WalletDataCache.removeWallet(address: wallet.address)
    }
    if selectedAccountID == wallet.id {
      if let next = wallets.first {
        select(next)
      } else {
        selectedAccountID = nil
        walletService.clear()
        account = nil
        onboardingComplete = false
      }
    }
    persist()
  }

  func rename(_ wallet: Account, label: String) {
    guard let index = wallets.firstIndex(where: { $0.id == wallet.id }) else { return }
    let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
    wallets[index].label = trimmed.isEmpty ? nil : trimmed
    if selectedAccountID == wallet.id { account = wallets[index] }
    persist()
  }

  // walletsStore.ts:326-358.
  func markBackedUp(_ ids: Set<UUID>, type: BackupProvider, date: Date, file: String?) {
    for index in wallets.indices where ids.contains(wallets[index].id) {
      wallets[index].backedUp = true
      wallets[index].backupType = type.rawValue
      wallets[index].backupDate = date
      wallets[index].backupFile = file
    }
    if let selected = wallets.first(where: { $0.id == selectedAccountID }) { account = selected }
    persist()
  }

  func clearBackupStatus() {
    for index in wallets.indices {
      Preference<Bool>.manualBackup(wallets[index].id).remove(in: defaults)
      if let groupID = wallets[index].groupID {
        Preference<Bool>.manualBackup(groupID).remove(in: defaults)
      }
      wallets[index].backedUp = false
      wallets[index].backupType = nil
      wallets[index].backupDate = nil
      wallets[index].backupFile = nil
    }
    if let selected = wallets.first(where: { $0.id == selectedAccountID }) { account = selected }
    persist()
  }

  private func appendAndSelect(_ wallet: Account) {
    wallets.append(wallet)
    select(wallet)
  }

  func importLedger(address: String, deviceID: UUID, path: String) throws {
    guard AddressValidation.isValidAddress(address) else { throw WalletError.invalidAddress }
    if let existing = wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame && !$0.isReadOnly }) {
      select(existing)
      return
    }
    var wallet = wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame }) ?? Account(address: address)
    wallet.isReadOnly = false
    wallet.ledgerDeviceID = deviceID
    wallet.ledgerDerivationPath = path
    if let index = wallets.firstIndex(where: { $0.id == wallet.id }) {
      wallets[index] = wallet
      select(wallet)
    } else {
      appendAndSelect(wallet)
    }
  }

  var hasWallet: Bool { account != nil }

  // MARK: Wallet lifecycle (real BIP39 via WalletCore)

  func createWallet() throws {
    try walletService.createWallet()
    try adoptSigningAccount()
  }

  func createAccount(inGroup groupID: UUID, index requestedIndex: Int? = nil) async throws {
    let index = requestedIndex ?? ((wallets.filter { $0.groupID == groupID }.compactMap(\.derivationIndex).max() ?? -1) + 1)
    do {
      let address = try await walletService.deriveAccount(groupID: groupID, index: index)
      let existing = wallets.firstIndex { $0.address.caseInsensitiveCompare(address) == .orderedSame }
      var wallet = existing.map { wallets[$0] } ?? Account(address: address)
      wallet.groupID = groupID
      wallet.derivationIndex = index
      wallet.isReadOnly = false
      wallet.ledgerDeviceID = nil
      wallet.ledgerDerivationPath = nil
      wallet.groupName = wallets.first(where: { $0.groupID == groupID })?.groupName
      wallet.imported = wallets.first(where: { $0.groupID == groupID })?.imported
      try walletService.saveSelectedSecret(for: wallet.id)
      if let existing {
        wallets[existing] = wallet
        select(wallet)
      } else {
        appendAndSelect(wallet)
      }
    } catch {
      walletService.selectSecret(for: account?.isReadOnly == false ? account?.id : nil, index: account?.derivationIndex ?? 0, address: account?.address, ledgerDeviceID: account?.ledgerDeviceID, ledgerPath: account?.ledgerDerivationPath)
      throw error
    }
  }

  func importWallet(mnemonic: String) throws {
    try walletService.importWallet(mnemonic: mnemonic)
    try adoptSigningAccount(imported: true)
  }

  func importPrivateKey(_ hex: String) throws {
    try walletService.importPrivateKey(hex: hex)
    try adoptSigningAccount(imported: true)
  }

  @MainActor
  func addSigningWallet(_ source: WalletService.PendingSecret, imported: Bool) async throws {
    let prepared = try await walletService.prepareSecret(source)
    let existing = wallets.first { $0.address.caseInsensitiveCompare(prepared.address) == .orderedSame }
    let newWallet = existing ?? Account(address: prepared.address)
    let id = newWallet.id
    try await walletService.savePreparedSecret(prepared, for: id)
    let current = wallets.first { $0.address.caseInsensitiveCompare(prepared.address) == .orderedSame }
    guard current?.id == existing?.id else { throw WalletError.keychain }
    var wallet = current ?? newWallet
    wallet.imported = imported
    wallet.isReadOnly = false
    wallet.ledgerDeviceID = nil
    wallet.ledgerDerivationPath = nil
    if prepared.hasMnemonic {
      wallet.groupID = wallet.groupID ?? wallet.id
      wallet.derivationIndex = wallet.derivationIndex ?? 0
    }
    if let index = wallets.firstIndex(where: { $0.id == wallet.id }) {
      wallets[index] = wallet
      select(wallet)
    } else {
      appendAndSelect(wallet)
    }
  }

  private func adoptSigningAccount(imported: Bool = false) throws {
    let address = try walletService.ethereumAddress()
    let existing = wallets.first { $0.address.caseInsensitiveCompare(address) == .orderedSame }
    var wallet = existing ?? Account(address: address)
    wallet.imported = imported
    wallet.isReadOnly = false
    wallet.ledgerDeviceID = nil
    wallet.ledgerDerivationPath = nil
    if walletService.hasMnemonic {
      wallet.groupID = wallet.groupID ?? wallet.id
      wallet.derivationIndex = wallet.derivationIndex ?? 0
    }
    do {
      try walletService.saveSelectedSecret(for: wallet.id)
    } catch {
      walletService.selectSecret(for: account?.isReadOnly == false ? account?.id : nil, index: account?.derivationIndex ?? 0, address: account?.address, ledgerDeviceID: account?.ledgerDeviceID, ledgerPath: account?.ledgerDerivationPath)
      throw error
    }
    if let index = wallets.firstIndex(where: { $0.id == wallet.id }) {
      wallets[index] = wallet
      select(wallet)
    } else {
      appendAndSelect(wallet)
    }
  }

  func completeOnboarding() {
    onboardingComplete = true
  }

  /// Watch an address (Rainbow EthereumWalletType.readOnly): no keys are held and sends are blocked.
  /// Onboarding completion is routed separately (`navigateAfterOnboarding`), as in useImportingWallet.
  func watch(address: String, name: String? = nil) {
    if let existing = wallets.first(where: { $0.address.caseInsensitiveCompare(address) == .orderedSame }) {
      select(existing)
    } else {
      appendAndSelect(Account(address: address, label: name, isReadOnly: true))
    }
  }

  @MainActor
  func refreshUserAssets() async {
    await assetStore.refresh(app: self)
  }

  @MainActor
  func refreshWalletInfo(useCachedENS: Bool = false) async {
    let targets = useCachedENS ? wallets : account.map { [$0] } ?? []
    let resolver = EnsResolver()
    for original in targets {
      if useCachedENS && original.ens != nil { continue }
      do {
        guard let name = try await resolver.name(forAddress: original.address) else { continue }
        var image = original.avatarURL
        if original.ens != name || image == nil {
          if let record = try? await resolver.text(forName: name, key: "avatar"),
             let resolved = try? await resolver.imageURL(record: record) {
            image = resolved
          }
        }
        guard !Task.isCancelled else { return }
        guard let index = wallets.firstIndex(where: { $0.id == original.id }),
              wallets[index].ens == original.ens,
              wallets[index].avatarURL == original.avatarURL else { continue }
        var updated = wallets[index]
        if updated.label == original.ens { updated.label = nil }
        updated.ens = name
        updated.avatarURL = image
        if account?.id == updated.id {
          account = updated
        } else {
          wallets[index] = updated
          persist()
        }
      } catch {}
    }
  }
}
