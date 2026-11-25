// Port of src/components/cards/RotatingLearnCard.tsx
// Sources: src/components/cards/RotatingLearnCard.tsx, LearnCard.tsx,
// src/components/cards/utils/constants.ts, src/languages/en_US.json (cards.learn).
// RotatingLearnCard: starts at 0; each press advances after 300 ms, wrapping at 9.
// GenericCard stretch: padding 20, radius 24, shadow 18, press scale 0.96;
// horizontal category gradient (dark mode), white primary except yellow's orange100.
// └── Stack spacing 36
//     ├── Box height 65 → Columns spacing 20
//     │   ├── Stack spacing 12: category 13pt bold; title 22pt heavy
//     │   └── IconOrb 36×36, category light color, emoji 17pt bold
//     └── description 13pt semibold, max 3 lines, primary color
// Recycler list reserves LEARN_CARD_HEIGHT = 185; card height is content-driven.

import SwiftUI

struct RotatingLearnCard: View {
  let onPress: (URL) -> Void
  @State private var index = 0

  var body: some View {
    let card = Self.cards[index]
    GenericCard(
      type: .stretch,
      color: card.category.shadow,
      gradient: LinearGradient(colors: card.category.gradient, startPoint: .leading, endPoint: .trailing),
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
      case .essentials: return "Essentials"
      case .stayingSafe: return "Staying Safe"
      case .web3: return "What is Web3?"
      case .apps: return "Apps and Connections"
      case .wallet: return "Navigating your Wallet"
      case .beginners: return "Beginner's Guides"
      }
    }

    var gradient: [Color] {
      switch self {
      case .essentials: return [.purple70, .purple60]
      case .stayingSafe: return [.pink70, .pink60]
      case .web3: return [.green70, .green60]
      case .apps: return [.blue70, .blue60]
      case .wallet: return [Color(hex: 0x001E59), Color(hex: 0x053085)]
      case .beginners: return [.yellow70, Color(hex: 0xFFCB0F)]
      }
    }

    var shadow: Color {
      switch self {
      case .essentials: return .purple60
      case .stayingSafe: return .pink60
      case .web3: return .green60
      case .apps: return .blue60
      case .wallet: return Color(hex: 0x053085)
      case .beginners: return Color(hex: 0xFFCB0F)
      }
    }

    var primary: Color { self == .beginners ? Color(hex: 0x3D1E0A) : .white }

    var secondary: Color {
      switch self {
      case .essentials: return .purple20
      case .stayingSafe: return .pink20
      case .web3: return .green20
      case .apps, .wallet: return .blue20
      case .beginners: return Color(hex: 0x7A600A)
      }
    }

    var orb: Color { self == .beginners ? .yellow20 : secondary }
  }

  private struct Card {
    let category: Category
    let emoji: String
    let url: URL
    let title: String
    let description: String

    init(_ category: Category, _ emoji: String, _ path: String, _ title: String, _ description: String) {
      self.category = category
      self.emoji = emoji
      self.url = URL(string: "https://learn.rainbow.me/" + path)!
      self.title = title
      self.description = description
    }
  }

  private static let cards: [Card] = [
    Card(.essentials, "🌈", "get-started-with-rainbow", "Get Started with Rainbow", "Welcome to Rainbow! We're so glad you're here. We've created this guide to help with the basics of Rainbow and get you started on your new Web3 and Ethereum journey."),
    Card(.essentials, "☮️", "the-importance-of-backups", "The Importance of Backups", "Keeping your wallet safe, secure, and backed up is essential to wallet ownership. Here we’ll chat about why it’s important to backup your wallet and the different methods that you can backup with."),
    Card(.essentials, "🔌", "connect-to-a-website-or-app", "Connect to a Website or App", "Now that you have an Ethereum wallet, you can login to certain websites using it. Instead of creating new accounts and passwords for every website you interact with, you'll just connect your wallet instead."),
    Card(.web3, "🧠", "understanding-web3", "Understanding Web3", "The internet has been evolving ever since it was created, and it has been through many eras. Web1 started during the 1990s, and it was a period marked by people connecting to the internet and reading what was there, but not publishing or contributing themselves."),
    Card(.stayingSafe, "🔒", "protect-your-wallet", "Protect Your Wallet", "One of the best parts of having an Ethereum wallet like Rainbow is that you are in total control of your money. Unlike a bank account from Wells Fargo or a crypto exchange like Coinbase, we do not hold your assets on your behalf."),
    Card(.stayingSafe, "🤬", "avoid-crypto-scams", "Avoid Crypto Scams", "Here at Rainbow, one of our goals is to make exploring the new world of Ethereum fun, friendly, and safe. You know what's not any of those things? Scams. They're mean, and no one likes them. We want to help you avoid them, so we wrote this brief guide to help you do exactly that!"),
    Card(.apps, "⚙️", "manage-connections-and-networks", "Manage Connections and Networks", "Many of the websites or applications you connect your wallet to require you to be using a specific network. Currently, most websites use the main Ethereum network and new connections to your wallet usually default to this network."),
    Card(.wallet, "⛑️", "supported-networks", "Supported Networks", "Up until recently, Rainbow and many other blockchain projects have only been compatible with Ethereum—the world's public decentralized ledger. Ethereum is extremely secure and highly reliable, but it isn't always well suited for speed and efficiency."),
    Card(.beginners, "⛵️", "collect-nfts-on-opensea", "Collect NFTs on OpenSea", "NFTs are digital collectibles that can be owned and traded. The acronym \"NFT\" stands for non-fungible token, and they can come in the form of anything from digital trading cards to digital art. There are even NFTs that act like certificates of authenticity for physical items.")
  ]
}
