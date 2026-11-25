// Port of src/screens/ExplainSheet.tsx
// SlackSheet: 415 + handle + safe bottom + extraHeight; padding 19, gap 15
// |- 47px emoji or 40px coin -> centered heavy title -> centered legacy body
// `- optional Read More, Got it: big actions, height 60
import SwiftUI

enum ExplainType: Identifiable {
  case gas(network: String, symbol: String, icon: URL?)
  case currentBaseFee(trend: BaseFeeTrend, value: String?)
  case maxBaseFee, minerTip, sendingToContract
  case ensPrimaryName, ensManager, ensOwner, ensResolver, ensConfiguration, ensOnChainDataWarning
  case unverified(symbol: String, explorerURL: URL?)
  case insufficientLiquidity, noRouteFound, noQuote, crossChainGas, routeSwaps, slippage
  case rainbowFee(percentage: String)

  enum BaseFeeTrend { case stable, falling, rising, surging, none }
  var id: String { String(describing: self) }
}

private struct ExplainContent {
  let emoji: String
  let title: String
  let text: String
  var extraHeight: CGFloat = 0
  var link: URL? = nil
  var secondaryText: String? = nil
}

struct ExplainSheet: View {
  let type: ExplainType
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL

  private var content: ExplainContent {
    switch type {
    case let .gas(network, _, _):
      return .init(emoji: "", title: "\(network) Network Fee", text: "This is the \"gas fee\" used by the \(network) blockchain to securely validate your transaction.\n\nThis fee varies depending on the complexity of your transaction and how busy the network is!", extraHeight: 2)
    case let .currentBaseFee(trend, _):
      let prefix = "The base fee is set by the Ethereum network and changes depending on how busy the network is."
      switch trend {
      case .stable: return .init(emoji: "🌞", title: "Current base fee", text: prefix + "\n\nNetwork traffic is stable right now. Have fun!", extraHeight: 28)
      case .falling: return .init(emoji: "📉", title: "Current base fee", text: prefix + "\n\nFees are dropping right now!", extraHeight: 2)
      case .rising: return .init(emoji: "🥵", title: "Current base fee", text: prefix + "\n\nFees are rising right now! It’s best to use a higher max base fee to avoid a stuck transaction.", extraHeight: 54)
      case .surging: return .init(emoji: "🎢", title: "Current base fee", text: prefix + "\n\nFees are unusually high right now! Unless your transaction is urgent, it’s best to wait for fees to drop.", extraHeight: 54)
      case .none: return .init(emoji: "⛽", title: "Current base fee", text: prefix, extraHeight: -40)
      }
    case .maxBaseFee: return .init(emoji: "📈", title: "Max Base Fee", text: "This is the maximum base fee you’re willing to pay for this transaction.\n\nSetting a higher max base fee prevents your transaction from getting stuck if fees rise.", extraHeight: -31)
    case .minerTip: return .init(emoji: "⛏", title: "Miner Tip", text: "The miner tip goes directly to the miner who confirms your transaction on the network.\n\nA higher tip makes your transaction more likely to be confirmed quickly.", extraHeight: -31)
    case .sendingToContract: return .init(emoji: "✋", title: "Hold your horses!", text: "The address you entered is for a smart contract.\n\nExcept for rare situations, you probably shouldn't do this. You could lose your assets or they might go to the wrong place.\n\nDouble check the address, verify it with the recipient, or contact support first.", extraHeight: 80)
    case .ensPrimaryName: return .init(emoji: "❓", title: "What does it mean to set my ENS name?", text: "People will be able to type your .eth name into dApps instead of your full Ethereum address when they want to send something to you, and dApps will be able to use your .eth name and profile to display information about you. This is also known as setting your ENS name to \"primary.\"", extraHeight: 50)
    case .ensManager: return .init(emoji: "❓", title: "What is the .eth manager?", text: "The manager of a .eth name is able to set and update its records, create subdomains of that name or manage its configuration. The manager is set by the owner of the .eth name and is also known as the ENS name's controller.", extraHeight: -30)
    case .ensOwner: return .init(emoji: "❓", title: "What is the .eth name owner?", text: "The owner of a .eth name has full and ultimate control over that name. They can transfer ownership of the name and allow someone else to manage the name for them if they choose (setting records etc). The owner is also known as the ENS name's registrant.")
    case .ensResolver: return .init(emoji: "❓", title: "What is a .eth resolver?", text: "A resolver is a contract that maps from name to the resource (e.g., cryptocurrency addresses, content hash, etc). Resolvers are pointed to by the resolver field of the registry.", extraHeight: -60)
    case .ensConfiguration: return .init(emoji: "❓", title: "What do these options mean?", text: "When sending an ENS name to someone else and making them the new ENS name owner, you may want to configure it for them in advance and save them a future transaction. Rainbow allows you to clear any profile information currently set for the name, configure the ENS name to point to the recipient's address and make the recipient address the manager of the name.", extraHeight: 80)
    case .ensOnChainDataWarning: return .init(emoji: "✋", title: "Heads up!", text: "The data you provide here will be stored on the Ethereum blockchain – meaning it will be visible to everyone and accessible by anyone. Do not share any data you are uncomfortable with publicizing.", extraHeight: -30)
    case let .unverified(symbol, url): return .init(emoji: "⚠️", title: "\(symbol) is Unverified", text: "Rainbow surfaces as many tokens as possible, but anyone can create a token, or claim to represent a project with a fake contract. \n\n Please review the token contract and always do research to ensure that you interact with tokens you trust.", extraHeight: 120, link: url)
    case .insufficientLiquidity: return .init(emoji: "🏦", title: "Insufficient Liquidity", text: "The exchanges don't have enough of the tokens you requested to complete this transaction. \n\n Still curious? Read more about AMMs and token liquidity.", extraHeight: -20, link: URL(string: "https://learn.rainbow.me/a-beginners-guide-to-liquidity-providing"))
    case .noRouteFound: return .init(emoji: "🚧", title: "No routes found", text: "We couldn’t find a route for this swap. A route may not exist for this swap, or the amount may be too small.", extraHeight: -90)
    case .noQuote: return .init(emoji: "🏦", title: "No quote available", text: "We couldn’t find quotes for this swap. This could be because there isn’t enough liquidity to swap or problems with how the token is implemented.", extraHeight: -90)
    case .crossChainGas: return .init(emoji: "", title: "Expect Bridge Delays", text: "This swap may take longer than expected to complete. \n\n Cross-chain swaps require bridging funds to the destination network, and bridges can sometimes take longer than expected to transfer funds. Your funds will remain safe during this time.", extraHeight: 40)
    case .routeSwaps: return .init(emoji: "🔀", title: "Swap Routing", text: "By default, Rainbow chooses the cheapest route possible for your swap. If you prefer to specifically use either 0x or 1inch, you can do that too.", link: URL(string: "https://learn.rainbow.me/swap-with-confidence-with-rainbow"), secondaryText: "Still curious? Read more about our approach to routing swaps.")
    case .slippage: return .init(emoji: "🌊", title: "Slippage", text: "Slippage occurs when the price of a swap changes during the time between you submitting your transaction and its confirmation. \n\nSetting a higher slippage tolerance increases the likelihood your swap will be successful, but may result in you getting a worse price.", extraHeight: 126, link: URL(string: "https://academy.shrimpy.io/post/what-is-slippage-how-to-avoid-slippage-on-defi-exchanges"), secondaryText: "Still curious? Read more about slippage and how it affects swaps.")
    case let .rainbowFee(percentage): return .init(emoji: "🌈", title: "Rainbow Fee", text: "Rainbow takes a \(percentage) fee from swaps. It’s part of what enables us to give you the best Ethereum experience possible.", extraHeight: -100)
    }
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 15) {
        if case let .gas(_, symbol, icon) = type {
          RainbowCoinIcon(icon: icon, symbol: symbol)
        } else if !content.emoji.isEmpty {
          Text(content.emoji).font(.system(size: 40)).frame(height: 47)
        }
        Text(content.title).font(.custom(RainbowWeight.heavy.rawValue, size: 22)).foregroundStyle(RColor.label).multilineTextAlignment(.center)
        if case let .currentBaseFee(_, value) = type, let value {
          Text(value).font(.custom(RainbowWeight.bold.rawValue, size: 17)).foregroundStyle(RColor.label)
        }
        bodyText(content.text)
        if let secondary = content.secondaryText { bodyText(secondary) }
        if let link = content.link {
          Button("Read More") { openURL(link) }.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(RColor.secondary80).frame(maxWidth: .infinity).frame(height: 60)
            .background(RColor.fill, in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
        }
        Button { dismiss() } label: {
          Text(isUnverified ? "Continue" : "Got it").frame(maxWidth: .infinity).frame(height: 60)
        }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 17)).foregroundStyle(RColor.Legacy.appleBlue)
        .background(RColor.Legacy.appleBlue.opacity(0.04), in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
        if isUnverified {
          Button("Go back") { dismiss() }.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(RColor.Legacy.appleBlue).frame(maxWidth: .infinity).frame(height: 60)
            .background(RColor.Legacy.appleBlue.opacity(0.1), in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
        }
      }.padding(19).frame(maxWidth: .infinity)
    }
    .background(RColor.surfacePrimaryElevated)
    .presentationDetents([.height(max(250, 435 + content.extraHeight))])
    .presentationDragIndicator(.visible)
  }

  private var isUnverified: Bool { if case .unverified = type { return true }; return false }
  private func bodyText(_ text: String) -> some View {
    Text(text).font(.custom(RainbowWeight.medium.rawValue, size: 17)).tracking(0.6)
      .foregroundStyle(RColor.secondary60).multilineTextAlignment(.center)
      .padding(.horizontal, 23).padding(.bottom, 15).frame(maxWidth: 376)
  }
}

extension View {
  func explainSheet(item: Binding<ExplainType?>) -> some View {
    sheet(item: item) { ExplainSheet(type: $0) }
  }
}
