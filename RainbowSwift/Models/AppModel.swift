import Foundation
import SwiftUI
import WalletCore

/// Rainbow account profile: label/ens/colorIndex/emoji as stored by initializeWalletProfilePreference.
struct Account: Identifiable, Hashable {
  let id: UUID
  var label: String?
  var ens: String?
  var address: String
  var colorIndex: Int
  var emoji: String
  /// Watched address with no keys (EthereumWalletType.readOnly).
  var isReadOnly: Bool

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

// MARK: - App model

@Observable
final class AppModel {
  var account: Account? {
    didSet {
      if oldValue?.address != account?.address { userAssets = nil }
    }
  }
  /// Wallet assets from the platform API, sorted by value. nil = not loaded yet (owned by UserAssetsStore).
  var userAssets: [WalletAsset]?

  private let assetStore = UserAssetsStore()
  private let walletService = WalletService.shared

  /// True once onboarding finishes; RootView switches to the wallet UI.
  var onboardingComplete = false

  var hasWallet: Bool { account != nil }

  // MARK: Wallet lifecycle (real BIP39 via WalletCore)

  func createWallet() throws {
    try walletService.createWallet()
    try adoptSigningAccount()
  }

  func importWallet(mnemonic: String) throws {
    try walletService.importWallet(mnemonic: mnemonic)
    try adoptSigningAccount()
  }

  func importPrivateKey(_ hex: String) throws {
    try walletService.importPrivateKey(hex: hex)
    try adoptSigningAccount()
  }

  private func adoptSigningAccount() throws {
    account = Account(address: try walletService.ethereumAddress())
  }

  func completeOnboarding() {
    onboardingComplete = true
  }

  /// Watch an address (Rainbow EthereumWalletType.readOnly): no keys are held and sends are blocked.
  func watch(address: String, name: String? = nil) {
    walletService.clear()
    account = Account(address: address, label: name, isReadOnly: true)
    onboardingComplete = true
  }

  @MainActor
  func refreshUserAssets() async {
    await assetStore.refresh(app: self)
  }
}
