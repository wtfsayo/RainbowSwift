// Port of src/screens/ExplainSheet.tsx
import SwiftUI

extension ExplainContent {
  static func network(name: String, icon: URL?) -> Self {
    let key = name.lowercased().replacingOccurrences(of: " ", with: "")
    let known = ["arbitrum", "apechain", "avalanche", "base", "blast", "bsc", "degen", "gravity", "gnosis", "ink", "linea", "opmainnet", "polygon", "scroll", "sanko", "zksync", "zora"]
    let prefix = known.contains(key) ? "explain.\(key)" : "explain.default_network_explainer"
    return .init(title: L.t("\(prefix).title", ["chainName": name]), text: L.t("\(prefix).text", ["chainName": name]), artwork: .network(icon), extraHeight: 120, link: URL(string: "https://learn.rainbow.me/layer-2-and-layer-3-networks?utm_medium=referral&utm_source=rainbow-app&campaign=explain"))
  }

  static func availableNetworks(symbol: String, networks: [ExplainNetwork]) -> Self {
    let names = networks.map(\.name).joined(separator: ", ")
    let title = networks.count > 1 ? L.t("explain.available_networks.title_plural", ["length": String(networks.count)]) : L.t("explain.available_networks.title_singular", ["network": networks.first?.name ?? ""])
    return .init(title: title, text: symbol.isEmpty || networks.isEmpty ? "" : L.t("explain.available_networks.text", ["tokenSymbol": symbol, "networks": names]), artwork: .networks(networks.map(\.icon)), extraHeight: -90)
  }
}
