// Port of src/screens/ExplainSheet.tsx
import SwiftUI

extension ExplainContent {
  static func outputDisabled(input: String?, output: String, from: ExplainNetwork?, to: ExplainNetwork?, crossChain: Bool, bridge: Bool) -> Self {
    let args = ["inputToken": input ?? "", "outputToken": output, "fromNetwork": from?.name ?? "", "toNetwork": to?.name ?? ""]
    let titleKey = input == nil ? "title_empty" : crossChain ? "title_crosschain" : "title"
    let textKey = crossChain ? (bridge ? "text_bridge" : "text_crosschain") : "text"
    return .init(title: L.t("explain.output_disabled.\(titleKey)", args), text: L.t("explain.output_disabled.\(textKey)", args), artwork: from.map { .network($0.icon) } ?? .none, extraHeight: -30)
  }

  static func smartWalletActivation(network: String, symbol: String, icon: URL?) -> Self {
    .init(title: L.t("explain.smart_wallet_activation.title"), text: L.t("explain.smart_wallet_activation.text", ["networkName": network]), artwork: .coin(symbol: symbol, icon: icon), extraHeight: 30)
  }

  static func feeOnTransfer(symbol: String, icon: URL?) -> Self {
    .init(title: L.t("explain.fee_on_transfer.title"), text: explainFragments("explain.fee_on_transfer", url: "https://learn.rainbow.me/fee-on-transfer-tokens", args: ["tokenName": symbol]), artwork: .coin(symbol: symbol, icon: icon), extraHeight: -70)
  }

  static func obtainL2Asset(network: ExplainNetwork, asset: String) -> Self {
    .init(title: L.t("explain.obtain_l2_asset.title", ["networkName": network.name]), text: explainFragments("explain.obtain_l2_asset", url: "https://learn.rainbow.me/layer-2-and-layer-3-networks", args: ["networkName": network.name, "tokenName": asset]), artwork: .network(network.icon), extraHeight: 40, action: .primaryWithBack(title: L.t("explain.go_to_hop_with_icon.text"), invokesContinue: false))
  }

  static func tokenPair(input: ExplainToken?, output: ExplainToken?, crossChain: Bool) -> Self {
    let key = crossChain ? "explain.cross_chain_swap" : "explain.no_quote"
    return .init(title: L.t("\(key).title"), text: L.t("\(key).text"), artwork: .tokenPair(input, output), extraHeight: crossChain ? 40 : -90)
  }

  static var insufficientLiquidity: Self { .init(title: L.t("explain.insufficient_liquidity.title"), text: explainFragments("explain.insufficient_liquidity", url: "https://learn.rainbow.me/a-beginners-guide-to-liquidity-providing"), artwork: .emoji("🏦"), extraHeight: -20) }
  static var noRouteFound: Self { .init(title: L.t("explain.no_route_found.title"), text: L.t("explain.no_route_found.fragment1") + L.t("explain.no_route_found.fragment2"), artwork: .emoji("🚧"), extraHeight: -90) }
  static var noQuote: Self { .init(title: L.t("explain.no_quote.title"), text: L.t("explain.no_quote.text"), artwork: .emoji("🏦"), extraHeight: -90) }
  static var crossChainGas: Self { .init(title: L.t("explain.cross_chain_swap.title"), text: L.t("explain.cross_chain_swap.text"), extraHeight: 40) }
  static var routeSwaps: Self { .init(title: L.t("explain.swap_routing.title"), text: L.t("explain.swap_routing.text"), artwork: .emoji("🔀"), secondaryText: explainFragments("explain.swap_routing.still_curious", url: "https://learn.rainbow.me/swap-with-confidence-with-rainbow")) }
  static var slippage: Self { .init(title: L.t("explain.slippage.title"), text: L.t("explain.slippage.text"), artwork: .emoji("🌊"), extraHeight: 126, secondaryText: explainFragments("explain.slippage.still_curious", url: "https://academy.shrimpy.io/post/what-is-slippage-how-to-avoid-slippage-on-defi-exchanges")) }
  static func rainbowFee(percentage: String) -> Self { .init(title: "Rainbow Fee", text: L.t("explain.rainbow_fee.text", ["feePercentage": percentage]), artwork: .emoji("🌈"), extraHeight: -100) }
}
