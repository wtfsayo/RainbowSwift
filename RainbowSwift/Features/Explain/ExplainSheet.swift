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
  case network(name: String, icon: URL?)
  case availableNetworks(symbol: String, networks: [ExplainNetwork])
  case outputDisabled(input: String?, output: String, from: ExplainNetwork?, to: ExplainNetwork?, crossChain: Bool, bridge: Bool)
  case smartWalletActivation(network: String, symbol: String, icon: URL?)
  case backup
  case feeOnTransfer(symbol: String, icon: URL?)
  case obtainL2Asset(network: ExplainNetwork, asset: String)
  case tokenPair(input: ExplainToken?, output: ExplainToken?, crossChain: Bool)


  enum BaseFeeTrend { case stable, falling, rising, surging, none }
  var id: String { String(describing: self) }
}
struct ExplainNetwork {
  let name: String
  let icon: URL?
}

struct ExplainToken {
  let symbol: String
  let icon: URL?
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
  var onContinue: (() -> Void)? = nil

  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL

  private var content: ExplainContent {
    switch type {
    case let .network(name, _):
      return .init(emoji: "", title: "What's \(name)?", text: "\(name) is a Layer 2 network that runs on top of Ethereum, enabling cheaper and faster transactions while still benefiting from the underlying security of Ethereum.")
    case let .availableNetworks(symbol, networks):
      let names = networks.map(\.name).joined(separator: ", ")
      return .init(emoji: "", title: networks.count > 1 ? "Available on \(networks.count) Networks" : "Available on the \(networks.first?.name ?? "") Network", text: symbol.isEmpty || networks.isEmpty ? "" : "\(symbol) is available on \(names). To move \(symbol) between networks, use a Bridge like Hop.", extraHeight: -90)
    case let .outputDisabled(input, output, from, to, crossChain, bridge):
      let source = from?.name ?? ""
      let destination = to?.name ?? ""
      let title = input.map { crossChain ? "Enter \(source) \($0) Instead" : "Enter \($0) Instead" } ?? "Choose a Token"
      let text = crossChain
        ? (bridge ? "Rainbow can't prepare a bridge based on the amount of \(output) you'd like to receive at the \(destination) destination. \n\n Try entering the amount of \(source) \(input ?? "") you’d like to bridge instead." : "Rainbow can't prepare swaps based on the amount of \(output) you'd like to receive. \n\n Try entering the amount of \(input ?? "") you’d like to swap instead.")
        : "For \(source), Rainbow can't prepare swaps based on the amount of \(output) you'd like to receive. \n\n Try entering the amount of \(input ?? "") you’d like to swap instead."
      return .init(emoji: "", title: title, text: text, extraHeight: -30)
    case let .smartWalletActivation(network, _, _):
      return .init(emoji: "", title: "Smart Wallet Activation", text: "This transaction includes a one-time Smart Wallet activation on \(network). This upgrades your wallet to support batched transactions and other smart account features.\n\nThe activation fee is included in the network fee for this swap.", extraHeight: 30)
    case .backup:
      return .init(emoji: "🔐", title: "Important", text: "Don't forget this password! It is separate from your iCloud password, and you should save it in a secure location.\n\nYou will need it in order to restore your wallet from the backup in the future.", extraHeight: 20)
    case let .feeOnTransfer(symbol, _):
      return .init(emoji: "", title: "Fee on Transfer Token", text: "This swap will fail in Rainbow because the \(symbol) contract adds extra fees.  \n\n Read [our guide](https://learn.rainbow.me/fee-on-transfer-tokens) for help swapping this token!", extraHeight: -70)
    case let .obtainL2Asset(network, asset):
      return .init(emoji: "", title: "No Tokens on \(network.name)", text: "You'll need to get other tokens on \(network.name) to swap for \(network.name) \(asset). \n\n Bridging tokens to \(network.name) is easy using a bridge like Hop. Still curious? [Read more](https://learn.rainbow.me/layer-2-and-layer-3-networks) about bridges.", extraHeight: 40)
    case let .tokenPair(_, _, crossChain):
      return crossChain
        ? .init(emoji: "", title: "Expect Bridge Delays", text: "This swap may take longer than expected to complete. \n\n Cross-chain swaps require bridging funds to the destination network, and bridges can sometimes take longer than expected to transfer funds. Your funds will remain safe during this time.", extraHeight: 40)
        : .init(emoji: "", title: "No quote available", text: "We couldn’t find quotes for this swap. This could be because there isn’t enough liquidity to swap or problems with how the token is implemented.", extraHeight: -90)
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
    case .insufficientLiquidity: return .init(emoji: "🏦", title: "Insufficient Liquidity", text: "The exchanges don't have enough of the tokens you requested to complete this transaction. \n\n Still curious? [Read more](https://learn.rainbow.me/a-beginners-guide-to-liquidity-providing) about AMMs and token liquidity.", extraHeight: -20)
    case .noRouteFound: return .init(emoji: "🚧", title: "No routes found", text: "We couldn’t find a route for this swap. A route may not exist for this swap, or the amount may be too small.", extraHeight: -90)
    case .noQuote: return .init(emoji: "🏦", title: "No quote available", text: "We couldn’t find quotes for this swap. This could be because there isn’t enough liquidity to swap or problems with how the token is implemented.", extraHeight: -90)
    case .crossChainGas: return .init(emoji: "", title: "Expect Bridge Delays", text: "This swap may take longer than expected to complete. \n\n Cross-chain swaps require bridging funds to the destination network, and bridges can sometimes take longer than expected to transfer funds. Your funds will remain safe during this time.", extraHeight: 40)
    case .routeSwaps: return .init(emoji: "🔀", title: "Swap Routing", text: "By default, Rainbow chooses the cheapest route possible for your swap. If you prefer to specifically use either 0x or 1inch, you can do that too.", secondaryText: "Still curious? [Read more](https://learn.rainbow.me/swap-with-confidence-with-rainbow) about our approach to routing swaps.")
    case .slippage: return .init(emoji: "🌊", title: "Slippage", text: "Slippage occurs when the price of a swap changes during the time between you submitting your transaction and its confirmation. \n\nSetting a higher slippage tolerance increases the likelihood your swap will be successful, but may result in you getting a worse price.", extraHeight: 126, secondaryText: "Still curious? [Read more](https://academy.shrimpy.io/post/what-is-slippage-how-to-avoid-slippage-on-defi-exchanges) about slippage and how it affects swaps.")
    case let .rainbowFee(percentage): return .init(emoji: "🌈", title: "Rainbow Fee", text: "Rainbow takes a \(percentage) fee from swaps. It’s part of what enables us to give you the best Ethereum experience possible.", extraHeight: -100)
    }
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 15) {
        logo
        Text(content.title).font(.custom(RainbowWeight.heavy.rawValue, size: 22)).foregroundStyle(RColor.label).multilineTextAlignment(.center)
        if case let .currentBaseFee(trend, value) = type, let value {
          let info = trendInfo(trend)
          Text(info.label.isEmpty ? value : "\(info.label) · \(value)")
            .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(info.color)
            .padding(.horizontal, 12).frame(height: 40)
            .overlay(Capsule().stroke(info.color.opacity(0.06), lineWidth: 2))
        }
        if case let .unverified(_, url) = type, let url {
          bodyText("Rainbow surfaces as many tokens as possible, but anyone can create a token, or claim to represent a project with a fake contract. \n\n Please review the [token contract](\(url.absoluteString)) and always do research to ensure that you interact with tokens you trust.")
        } else {
          bodyText(content.text)
        }
        if let secondary = content.secondaryText { bodyText(secondary) }
        if let link = content.link, !isUnverified {
          Button("Read More") { openURL(link) }.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(RColor.secondary80).frame(maxWidth: .infinity).frame(height: 60)
            .background(RColor.fill, in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
        }
        Button {
          dismiss()
          if isUnverified { onContinue?() }
        } label: {
          Text(isUnverified ? "Continue" : isL2 ? "Go to the Hop Bridge 􀮶" : "Got it").frame(maxWidth: .infinity).frame(height: 60)
        }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 17)).foregroundStyle(isUnverified || isL2 ? RColor.secondary80 : RColor.Legacy.appleBlue)
        .background((isUnverified || isL2 ? RColor.secondary80 : RColor.Legacy.appleBlue).opacity(0.04), in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
        if isUnverified || isL2 {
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
  private var isL2: Bool { if case .obtainL2Asset = type { return true }; return false }

  @ViewBuilder private var logo: some View {
    switch type {
    case let .gas(_, symbol, icon), let .smartWalletActivation(_, symbol, icon), let .feeOnTransfer(symbol, icon):
      RainbowCoinIcon(icon: icon, symbol: symbol)
    case let .network(_, icon):
      networkIcon(icon)
    case let .outputDisabled(_, _, from, _, _, _):
      if let from { networkIcon(from.icon) }
    case let .obtainL2Asset(network, _):
      networkIcon(network.icon)
    case let .availableNetworks(_, networks):
      HStack(spacing: -12) {
        ForEach(Array(networks.enumerated()), id: \.offset) { _, network in networkIcon(network.icon) }
      }
    case let .tokenPair(input, output, _):
      HStack(spacing: 35) {
        if let input { RainbowCoinIcon(icon: input.icon, symbol: input.symbol) }
        Image(systemName: "chevron.right.2").foregroundStyle(RColor.labelTertiary)
        if let output { RainbowCoinIcon(icon: output.icon, symbol: output.symbol) }
      }.padding(.bottom, 10)
    default:
      if !content.emoji.isEmpty { Text(content.emoji).font(.system(size: 40)).frame(height: 47) }
    }
  }

  private func networkIcon(_ url: URL?) -> some View {
    AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }
      .frame(width: 40, height: 40).clipShape(Circle())
  }

  private func trendInfo(_ trend: ExplainType.BaseFeeTrend) -> (label: String, color: Color) {
    switch trend {
    case .stable: return ("􀆮  Stable", RColor.Legacy.yellowFavorite)
    case .falling: return ("􀄱 Falling", RColor.Legacy.green)
    case .rising: return ("􀰾  Rising", RColor.Legacy.orange)
    case .surging: return ("􀇿  Surging", RColor.Legacy.red)
    case .none: return ("", RColor.Legacy.appleBlue)
    }
  }
  private func bodyText(_ text: String) -> some View {
    Text((try? AttributedString(markdown: text)) ?? AttributedString(text)).font(.custom(RainbowWeight.medium.rawValue, size: 17)).tracking(0.6)
      .foregroundStyle(RColor.secondary60).multilineTextAlignment(.center)
      .padding(.horizontal, 23).padding(.bottom, 15).frame(maxWidth: 376)
  }
}

extension View {
  func explainSheet(item: Binding<ExplainType?>, onContinue: (() -> Void)? = nil) -> some View {
    sheet(item: item) { ExplainSheet(type: $0, onContinue: onContinue) }
  }
}
