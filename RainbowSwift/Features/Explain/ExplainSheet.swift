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
  case walletConnectInvalidNamespaces(message: String)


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

  private func fragments(_ key: String, url: String, args: [String: String] = [:]) -> String {
    L.t("\(key).fragment1", args) + "[" + L.t("\(key).fragment2", args) + "](" + url + ")" + L.t("\(key).fragment3", args)
  }

  private var content: ExplainContent {
    switch type {
    case let .network(name, _):
      let key = name.lowercased().replacingOccurrences(of: " ", with: "")
      let known = ["arbitrum", "apechain", "avalanche", "base", "blast", "bsc", "degen", "gravity", "gnosis", "ink", "linea", "opmainnet", "polygon", "scroll", "sanko", "zksync", "zora"]
      let prefix = known.contains(key) ? "explain.\(key)" : "explain.default_network_explainer"
      return .init(emoji: "", title: L.t("\(prefix).title", ["chainName": name]), text: L.t("\(prefix).text", ["chainName": name]), extraHeight: 120, link: URL(string: "https://learn.rainbow.me/layer-2-and-layer-3-networks?utm_medium=referral&utm_source=rainbow-app&campaign=explain"))
    case let .availableNetworks(symbol, networks):
      let names = networks.map(\.name).joined(separator: ", ")
      let title = networks.count > 1
        ? L.t("explain.available_networks.title_plural", ["length": String(networks.count)])
        : L.t("explain.available_networks.title_singular", ["network": networks.first?.name ?? ""])
      return .init(emoji: "", title: title, text: symbol.isEmpty || networks.isEmpty ? "" : L.t("explain.available_networks.text", ["tokenSymbol": symbol, "networks": names]), extraHeight: -90)
    case let .outputDisabled(input, output, from, to, crossChain, bridge):
      let args = ["inputToken": input ?? "", "outputToken": output, "fromNetwork": from?.name ?? "", "toNetwork": to?.name ?? ""]
      let titleKey = input == nil ? "title_empty" : crossChain ? "title_crosschain" : "title"
      let textKey = crossChain ? (bridge ? "text_bridge" : "text_crosschain") : "text"
      return .init(emoji: "", title: L.t("explain.output_disabled.\(titleKey)", args), text: L.t("explain.output_disabled.\(textKey)", args), extraHeight: -30)
    case let .smartWalletActivation(network, _, _):
      return .init(emoji: "", title: L.t("explain.smart_wallet_activation.title"), text: L.t("explain.smart_wallet_activation.text", ["networkName": network]), extraHeight: 30)
    case .backup:
      return .init(emoji: "🔐", title: L.t("explain.backup.title"), text: L.t("back_up.explainers.backup", ["cloudPlatformName": "iCloud"]), extraHeight: 20)
    case let .feeOnTransfer(symbol, _):
      return .init(emoji: "", title: L.t("explain.fee_on_transfer.title"), text: fragments("explain.fee_on_transfer", url: "https://learn.rainbow.me/fee-on-transfer-tokens", args: ["tokenName": symbol]), extraHeight: -70)
    case let .obtainL2Asset(network, asset):
      return .init(emoji: "", title: L.t("explain.obtain_l2_asset.title", ["networkName": network.name]), text: fragments("explain.obtain_l2_asset", url: "https://learn.rainbow.me/layer-2-and-layer-3-networks", args: ["networkName": network.name, "tokenName": asset]), extraHeight: 40)
    case let .tokenPair(_, _, crossChain):
      let key = crossChain ? "explain.cross_chain_swap" : "explain.no_quote"
      return .init(emoji: "", title: L.t("\(key).title"), text: L.t("\(key).text"), extraHeight: crossChain ? 40 : -90)
    case let .gas(network, _, _):
      return .init(emoji: "", title: L.t("explain.gas.title", ["networkName": network]), text: L.t("explain.gas.text", ["networkName": network]), extraHeight: 2)
    case let .currentBaseFee(trend, _):
      let prefix = L.t("explain.base_fee.text_prefix")
      let title = L.t("explain.base_fee.title")
      switch trend {
      case .stable: return .init(emoji: "🌞", title: title, text: prefix + L.t("explain.base_fee.text_stable"), extraHeight: 28)
      case .falling: return .init(emoji: "📉", title: title, text: prefix + L.t("explain.base_fee.text_falling"), extraHeight: 2)
      case .rising: return .init(emoji: "🥵", title: title, text: prefix + L.t("explain.base_fee.text_rising"), extraHeight: 54)
      case .surging: return .init(emoji: "🎢", title: title, text: prefix + L.t("explain.base_fee.text_surging"), extraHeight: 54)
      case .none: return .init(emoji: "⛽", title: title, text: prefix, extraHeight: -40)
      }
    case .maxBaseFee: return .init(emoji: "📈", title: L.t("explain.max_base_fee.title"), text: L.t("explain.max_base_fee.text"), extraHeight: -31)
    case .minerTip: return .init(emoji: "⛏", title: L.t("explain.miner_tip.title"), text: L.t("explain.miner_tip.text"), extraHeight: -31)
    case .sendingToContract: return .init(emoji: "✋", title: L.t("explain.sending_to_contract.title"), text: L.t("explain.sending_to_contract.text"), extraHeight: 80)
    case .ensPrimaryName: return .init(emoji: "❓", title: L.t("explain.ens_primary_name.title"), text: L.t("explain.ens_primary_name.text"), extraHeight: 50)
    case .ensManager: return .init(emoji: "❓", title: L.t("explain.ens_manager.title"), text: L.t("explain.ens_manager.text"), extraHeight: -30)
    case .ensOwner: return .init(emoji: "❓", title: L.t("explain.ens_owner.title"), text: L.t("explain.ens_owner.text"))
    case .ensResolver: return .init(emoji: "❓", title: L.t("explain.ens_resolver.title"), text: L.t("explain.ens_resolver.text"), extraHeight: -60)
    case .ensConfiguration: return .init(emoji: "❓", title: L.t("explain.ens_configuration.title"), text: L.t("explain.ens_configuration.text"), extraHeight: 80)
    case .ensOnChainDataWarning: return .init(emoji: "✋", title: L.t("explain.ens_on_chain_data_warning.title"), text: L.t("explain.ens_on_chain_data_warning.text"), extraHeight: -30)
    case let .unverified(symbol, url): return .init(emoji: "⚠️", title: L.t("explain.unverified.title", ["symbol": symbol]), text: L.t("explain.unverified.fragment1") + L.t("explain.unverified.fragment2") + L.t("explain.unverified.fragment3"), extraHeight: 120, link: url)
    case .insufficientLiquidity: return .init(emoji: "🏦", title: L.t("explain.insufficient_liquidity.title"), text: fragments("explain.insufficient_liquidity", url: "https://learn.rainbow.me/a-beginners-guide-to-liquidity-providing"), extraHeight: -20)
    case .noRouteFound: return .init(emoji: "🚧", title: L.t("explain.no_route_found.title"), text: L.t("explain.no_route_found.fragment1") + L.t("explain.no_route_found.fragment2"), extraHeight: -90)
    case .noQuote: return .init(emoji: "🏦", title: L.t("explain.no_quote.title"), text: L.t("explain.no_quote.text"), extraHeight: -90)
    case .crossChainGas: return .init(emoji: "", title: L.t("explain.cross_chain_swap.title"), text: L.t("explain.cross_chain_swap.text"), extraHeight: 40)
    case .routeSwaps: return .init(emoji: "🔀", title: L.t("explain.swap_routing.title"), text: L.t("explain.swap_routing.text"), secondaryText: fragments("explain.swap_routing.still_curious", url: "https://learn.rainbow.me/swap-with-confidence-with-rainbow"))
    case .slippage: return .init(emoji: "🌊", title: L.t("explain.slippage.title"), text: L.t("explain.slippage.text"), extraHeight: 126, secondaryText: fragments("explain.slippage.still_curious", url: "https://academy.shrimpy.io/post/what-is-slippage-how-to-avoid-slippage-on-defi-exchanges"))
    case let .rainbowFee(percentage): return .init(emoji: "🌈", title: "Rainbow Fee", text: L.t("explain.rainbow_fee.text", ["feePercentage": percentage]), extraHeight: -100)
    case let .walletConnectInvalidNamespaces(message): return .init(emoji: "", title: L.t("walletconnect.errors.generic_title"), text: L.t("walletconnect.errors.namespaces_invalid") + "\n\n" + message)
    }
  }

  var body: some View {
    if case .walletConnectInvalidNamespaces = type {
      VStack(spacing: 0) {
        Text(content.title)
          .font(.custom(RainbowWeight.heavy.rawValue, size: 22))
          .foregroundStyle(RColor.label)
          .multilineTextAlignment(.center)
          .frame(height: 55)
        ScrollView {
          bodyText(content.text)
        }
        .frame(maxHeight: 187)
        Button(L.t("walletconnect.errors.go_back")) { dismiss() }
          .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
          .foregroundStyle(RColor.Legacy.appleBlue)
          .frame(maxWidth: .infinity).frame(height: 52)
          .background(RColor.Legacy.appleBlue.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
          .padding(.top, 20)
      }
      .padding(.vertical, 44).padding(.horizontal, 32)
      .background(RColor.surfacePrimaryElevated)
      .presentationDetents([.height(400)])
      .presentationDragIndicator(.visible)
    } else {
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
          bodyText(fragments("explain.unverified", url: url.absoluteString))
        } else {
          bodyText(content.text)
        }
        if let secondary = content.secondaryText { bodyText(secondary) }
        if let link = content.link, !isUnverified {
          Button(L.t("explain.read_more")) { openURL(link) }.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(RColor.secondary80).frame(maxWidth: .infinity).frame(height: 60)
            .background(RColor.fill, in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
        }
        Button {
          dismiss()
          if isUnverified { onContinue?() }
        } label: {
          Text(L.t(isUnverified ? "button.continue" : isL2 ? "explain.go_to_hop_with_icon.text" : "button.got_it")).frame(maxWidth: .infinity).frame(height: 60)
        }
        .font(.custom(RainbowWeight.heavy.rawValue, size: 17)).foregroundStyle(isUnverified || isL2 ? RColor.secondary80 : RColor.Legacy.appleBlue)
        .background((isUnverified || isL2 ? RColor.secondary80 : RColor.Legacy.appleBlue).opacity(0.04), in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
        if isUnverified || isL2 {
          Button(L.t("button.go_back_lowercase")) { dismiss() }.font(.custom(RainbowWeight.heavy.rawValue, size: 17))
            .foregroundStyle(RColor.Legacy.appleBlue).frame(maxWidth: .infinity).frame(height: 60)
            .background(RColor.Legacy.appleBlue.opacity(0.06), in: RoundedRectangle(cornerRadius: 18)).buttonStyle(.pressAnimation())
        }
      }.padding(19).frame(maxWidth: .infinity)
    }
    .background(RColor.surfacePrimaryElevated)
    .presentationDetents([.height(max(250, 435 + content.extraHeight))])
    .presentationDragIndicator(.visible)
    }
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
        HStack(spacing: -6) {
          RText("􀯻", .deprecated16, weight: .semibold, token: .secondary60)
          RText("􀯻", .deprecated16, weight: .semibold, token: .secondary40)
        }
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

  // ExplainSheet.tsx:668-674 GAS_TRENDS (features/gas/utils/gas.ts:70-96) reads `@/styles/colors`' default export, which spreads
  // the light palette once at import, so these stay light-theme values in dark mode (yellowFavorite is identical in both).
  private func trendInfo(_ trend: ExplainType.BaseFeeTrend) -> (label: String, color: Color) {
    switch trend {
    case .stable: return ("􀆮  " + L.t("gas.card.stable"), RColor.Legacy.yellowFavorite)
    case .falling: return ("􀄱 " + L.t("gas.card.falling"), .green60)
    case .rising: return ("􀰾  " + L.t("gas.card.rising"), .orange60)
    case .surging: return ("􀇿  " + L.t("gas.card.surging"), .red60)
    case .none: return ("", .blue60)
    }
  }
  private func bodyText(_ text: String) -> some View {
    Text((try? AttributedString(markdown: text)) ?? AttributedString(text)).font(.custom(RainbowWeight.medium.rawValue, size: 17)).tracking(0.6)
      .foregroundStyle(RColor.secondary60).multilineTextAlignment(.center)
      .tint(RColor.Legacy.appleBlue)
      .padding(.horizontal, 23).padding(.bottom, 15).frame(maxWidth: 376)
  }
}

extension View {
  func explainSheet(item: Binding<ExplainType?>, onContinue: (() -> Void)? = nil) -> some View {
    sheet(item: item) { ExplainSheet(type: $0, onContinue: onContinue) }
  }
}
