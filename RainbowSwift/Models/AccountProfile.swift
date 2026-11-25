import SwiftUI

// Port of account identity derivation used by Rainbow when a wallet is created:
//   src/utils/profileUtils.ts — avatars table, hashCode, addressHashedIndex/Emoji/ColorIndex
//   src/model/wallet.ts:536 — colorIndexForWallet = addressHashedColorIndex(address) || 0
//   src/features/wallet/data/initializeWalletProfilePreference.ts — accountSymbol = addressHashedEmoji
//   src/state/wallets/walletsStore.ts formatAccountLabel + ProfileNameRow fallback
//     → name = label (emoji stripped, != address) || ens || abbreviateAddress(address, 4, 4)
enum AccountProfile {
  /// `avatars` from profileUtils.ts, in order: (emoji, colorIndex into avatarBackgrounds).
  static let avatars: [(emoji: String, colorIndex: Int)] = [
    ("🌶", 0), ("🤑", 1), ("🐙", 2), ("🫐", 3), ("🐳", 4), ("🤶", 0), ("🌲", 5), ("🌞", 6),
    ("🐒", 7), ("🐵", 8), ("🦊", 9), ("🐼", 10), ("🦄", 11), ("🐷", 12), ("🐧", 13), ("🦩", 8),
    ("👽", 14), ("🎈", 0), ("🍉", 8), ("🎉", 1), ("🐲", 15), ("🌎", 16), ("🍊", 17), ("🐭", 18),
    ("🍣", 19), ("🐥", 1), ("👾", 20), ("🥦", 15), ("👹", 0), ("🙀", 17), ("⛱", 4), ("⛵️", 21),
    ("🥳", 17), ("🤯", 8), ("🤠", 22),
  ]

  /// JS `hashCode`: hash = (hash << 5) - hash + charCodeAt(i), truncated to int32 each step.
  /// Iterates UTF-16 code units, matching `String.prototype.charCodeAt`.
  static func hashCode(_ text: String) -> Int32 {
    var hash: Int32 = 0
    for unit in text.utf16 {
      hash = (hash &<< 5) &- hash &+ Int32(unit)
    }
    return hash
  }

  /// `Math.abs(hashCode(address.toLowerCase()) % emojiCount)` — JS `%` keeps the dividend's sign.
  static func addressHashedIndex(_ address: String) -> Int {
    let remainder = Int(hashCode(address.lowercased())) % avatars.count
    return abs(remainder)
  }

  static func addressHashedEmoji(_ address: String) -> String {
    avatars[addressHashedIndex(address)].emoji
  }

  static func addressHashedColorIndex(_ address: String) -> Int {
    avatars[addressHashedIndex(address)].colorIndex
  }

  /// `abbreviateAddress(address, truncationLength = 4, firstSectionLength = 4)` from
  /// features/address/core/formatAddress.ts, as ProfileNameRow calls it.
  static func abbreviateAddress(_ address: String, truncationLength: Int = 6, firstSectionLength: Int? = nil) -> String {
    guard !address.isEmpty else { return "" }
    let head = address.prefix(firstSectionLength ?? truncationLength)
    let tail = address.suffix(truncationLength)
    return "\(head)...\(tail)"
  }

  /// ProfileNameRow `name`: formatAccountLabel(...) || abbreviateAddress(address, 4, 4).
  static func displayName(address: String, label: String?, ens: String?) -> String {
    let trimmed = label?.trimmingCharacters(in: .whitespaces)
    let formatted = (trimmed == address) ? nil : trimmed
    if let formatted, !formatted.isEmpty { return formatted }
    if let ens, !ens.isEmpty { return ens }
    return abbreviateAddress(address, truncationLength: 4, firstSectionLength: 4)
  }
}
