// Port of src/components/cards/RotatingLearnCard.tsx
// Sources: src/components/cards/RotatingLearnCard.tsx, LearnCard.tsx,
// src/components/cards/utils/constants.ts, src/languages/en_US.json (cards.learn).
// RotatingLearnCard: starts at 0; each press advances after 300 ms, wrapping at 9.
// GenericCard stretch: padding 20, radius 24, shadow 18, press scale 0.96;
// horizontal category gradient (constants.ts:5-66, dark/light colorways), white primary except yellow's orange100.
// └── Stack spacing 36
//     ├── Box height 65 → Columns spacing 20
//     │   ├── Stack spacing 12: category 13pt bold; title 22pt heavy
//     │   └── IconOrb 36×36, category light color, emoji 17pt bold
//     └── description 13pt semibold, max 3 lines, primary color
// Recycler list reserves LEARN_CARD_HEIGHT = 185; card height is content-driven.

import SwiftUI

struct RotatingLearnCard: View {
  let onPress: (URL) -> Void
  @Environment(\.colorScheme) private var colorScheme
  @State private var index = 0

  var body: some View {
    let card = Self.cards[index]
    GenericCard(
      color: card.category.shadow,
      gradient: LinearGradient(colors: card.category.gradient(isDark: colorScheme == .dark), startPoint: .leading, endPoint: .trailing),
      onPress: {
        onPress(card.url)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
          index = (index + 1) % Self.cards.count
        }
      }
    ) {
      VStack(alignment: .leading, spacing: 36) {
        HStack(alignment: .top, spacing: 20) {
          VStack(alignment: .leading, spacing: 12) {
            RText(card.category.title, .caption13, weight: .bold, color: card.category.secondary)
            RText(card.title, .heading22, weight: .heavy, color: card.category.primary)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          IconOrb(color: card.category.orb, icon: card.emoji)
        }
        .frame(height: 65, alignment: .top)
        RText(card.description, .caption13, weight: .semibold, color: card.category.primary, numberOfLines: 3)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }

  private enum Category {
    case essentials, stayingSafe, web3, apps, wallet, beginners

    var title: String {
      switch self {
      case .essentials: return L.t("cards.learn.categories.essentials")
      case .stayingSafe: return L.t("cards.learn.categories.staying_safe")
      case .web3: return L.t("cards.learn.categories.what_is_web3")
      case .apps: return L.t("cards.learn.categories.apps_and_connections")
      case .wallet: return L.t("cards.learn.categories.navigating_your_wallet")
      case .beginners: return L.t("cards.learn.categories.beginners_guides")
      }
    }

    /// constants.ts:5-66 `gradient: isDarkMode ? [dark…] : [light…]` per colorway.
    func gradient(isDark: Bool) -> [Color] {
      switch self {
      case .essentials: return isDark ? [.purple70, .purple60] : [.purple60, RColor.Wallet.learnPurple]
      case .stayingSafe: return isDark ? [.pink70, .pink60] : [.pink60, RColor.Wallet.learnPink]
      case .web3: return isDark ? [.green70, .green60] : [.green60, RColor.Wallet.learnGreen]
      case .apps: return isDark ? [.blue70, .blue60] : [.blue60, RColor.FeatureHint.accent]
      case .wallet: return isDark ? [RColor.Wallet.learnNavy, RColor.Wallet.learnBlue] : [RColor.Wallet.learnBlue, .blue80]
      case .beginners: return isDark ? [.yellow70, RColor.tokenSearchFavorite] : [RColor.tokenSearchFavorite, RColor.tokenSearchWarning]
      }
    }

    var shadow: Color {
      switch self {
      case .essentials: return .purple60
      case .stayingSafe: return .pink60
      case .web3: return .green60
      case .apps: return .blue60
      case .wallet: return RColor.Wallet.learnBlue
      case .beginners: return RColor.tokenSearchFavorite
      }
    }

    var primary: Color { self == .beginners ? RColor.Wallet.learnBrown : .white }

    var secondary: Color {
      switch self {
      case .essentials: return .purple20
      case .stayingSafe: return .pink20
      case .web3: return .green20
      case .apps, .wallet: return .blue20
      case .beginners: return RColor.Wallet.learnGoldText
      }
    }

    var orb: Color { self == .beginners ? .yellow20 : secondary }
  }

  private struct Card {
    let category: Category
    let emoji: String
    let url: URL
    let key: String
    var title: String { L.t("cards.learn.cards.\(key).title") }
    var description: String { L.t("cards.learn.cards.\(key).description") }

    init(_ category: Category, _ emoji: String, _ path: String, _ key: String) {
      self.category = category
      self.emoji = emoji
      self.url = URL(string: "https://learn.rainbow.me/" + path)!
      self.key = key
    }
  }

  private static let cards: [Card] = [
    Card(.essentials, "🌈", "get-started-with-rainbow", "get_started"),
    Card(.essentials, "☮️", "the-importance-of-backups", "backups"),
    Card(.essentials, "🔌", "connect-to-a-website-or-app", "connect_to_dapp"),
    Card(.web3, "🧠", "understanding-web3", "understanding_web3"),
    Card(.stayingSafe, "🔒", "protect-your-wallet", "protect_wallet"),
    Card(.stayingSafe, "🤬", "avoid-crypto-scams", "avoid_scams"),
    Card(.apps, "⚙️", "manage-connections-and-networks", "manage_connections"),
    Card(.wallet, "⛑️", "supported-networks", "supported_networks"),
    Card(.beginners, "⛵️", "collect-nfts-on-opensea", "collect_nfts")
  ]
}
