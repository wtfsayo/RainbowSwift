import Foundation
import SwiftUI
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
    do { return try JSONDecoder().decode([Account].self, from: data) }
    catch {
      Log.error("[accounts] Failed to decode saved wallets: \(error.localizedDescription)")
      return []
    }
  }

  nonisolated static func selectedAccount(defaults: UserDefaults = .standard) -> Account? {
    selectedAccount(in: accounts(defaults: defaults), defaults: defaults)
  }

  nonisolated static func selectedAccount(in accounts: [Account], defaults: UserDefaults = .standard) -> Account? {
    let id = Preference<String?>.selectedAccountID.value(in: defaults).flatMap(UUID.init(uuidString:))
    return accounts.first { $0.id == id } ?? accounts.first
  }
}
