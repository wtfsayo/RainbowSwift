// Port of src/features/placements/surfaces/stores/surfaceStore.ts
import Foundation
import Observation

// src/features/placements/surfaces/stores/surfaceStore.ts:32-49;
// src/features/placements/stores/derived/tokensPlacementStore.ts:79-105,145-155.
struct DiscoverSurfaceNode: Identifiable, Codable {
  let id: String
  let label: String
  let display: String?
  let placement: String?
  let limit: Int?
  let items: [DiscoverSurfaceNode]?

  init?(_ fields: [String: Any]) {
    guard let id = fields["id"] as? String, !id.isEmpty,
          Self.isEnabled(fields["enabled"]) else { return nil }
    self.id = id
    label = fields["label"] as? String ?? id
    display = fields["display"] as? String
    placement = fields["placement"] as? String
    limit = fields["limit"] as? Int
    items = (fields["items"] as? [[String: Any]])?.compactMap(DiscoverSurfaceNode.init)
  }

  // filterSurface.ts:46-56: optional activation window.
  private static func isEnabled(_ value: Any?) -> Bool {
    if let enabled = value as? Bool { return enabled }
    guard let window = value as? [String: Any] else { return value == nil }
    let formatter = ISO8601DateFormatter()
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    func parse(_ value: Any?) -> Date? {
      guard let text = value as? String else { return nil }
      return fractional.date(from: text) ?? formatter.date(from: text)
    }
    if window["startsAt"] != nil {
      guard let start = parse(window["startsAt"]), start <= Date() else { return false }
    }
    if window["endsAt"] != nil {
      guard let end = parse(window["endsAt"]), end > Date() else { return false }
    }
    return true
  }
}
struct DiscoverMarketToken: Identifiable, Sendable {
  let id: String
  let address: String
  let chainId: Int
  let name: String
  let symbol: String
  let decimals: Int
  let iconURL: URL?
  let price: Double
  let change: Double
  let points: [Double]

  func walletAsset(networks: [Int: BackendNetwork]) -> WalletAsset {
    let asset = PlatformAsset(address: address, chainId: LossyInt(chainId), name: name, symbol: symbol,
      decimals: decimals, type: nil, iconUrl: iconURL?.absoluteString, network: nil, verified: true,
      transferable: nil, probableSpam: nil, mainnetAddress: nil, colors: nil, price: nil, networks: nil)
    return WalletAsset(UserAsset(asset: asset, quantity: "0", updatedAt: nil, value: "0", smallBalance: nil), networks: networks)
  }
}

@MainActor @Observable final class DiscoverSurfaceStore {
  var tabs: [DiscoverSurfaceNode] = []
  var tokens: [String: [DiscoverMarketToken]] = [:]
  var perps: [String: [PerpsMarket]] = [:]
  var predictions: [String: [PolymarketEvent]] = [:]
  var placementSources: [String: String] = [:]
  @ObservationIgnored private var loadingTask: Task<Void, Never>?

  func load() async {
    if let loadingTask {
      await loadingTask.value
      return
    }
    let task = Task { [self] in
      await loadContent()
      loadingTask = nil
    }
    loadingTask = task
    await task.value
  }

  private func loadContent() async {
    defer {
      for section in tabs.flatMap({ $0.items ?? [] }) {
        guard let placement = section.placement else { continue }
        if section.display == "market_cell.list", tokens[placement] == nil, perps[placement] == nil {
          tokens[placement] = []
        } else if section.display == "market_pill.carousel" || section.display == "market_tile.carousel" {
          if perps[placement] == nil { perps[placement] = [] }
        } else if section.display == "prediction_tile_widget.carousel", predictions[placement] == nil {
          predictions[placement] = []
        }
      }
    }
    await fetchContent()
  }

  private func fetchContent() async {

    if let fields = try? await FirestoreClient().document("surfaces/discover"),
       let nodes = fields["items"] as? [[String: Any]] {
      let fetched = nodes.compactMap(DiscoverSurfaceNode.init).filter { $0.id != "sports" && !($0.items ?? []).isEmpty }
      if !fetched.isEmpty {
        tabs = fetched
      }
    }
    async let perpLoad: Void = loadPerps()
    async let predictionLoad: Void = loadPredictions()
    for section in tabs.flatMap({ $0.items ?? [] }) where section.display == "market_cell.list" {
      guard let placement = section.placement,
            let fields = try? await FirestoreClient().document("placements/\(placement)"),
            fields["version"] as? Int == 2, fields["source"] as? String == "rainbow",
            fields["type"] as? String == "token", let items = fields["items"] as? [[String: Any]] else { continue }
      var seen = Set<String>()
      let refs = items.compactMap { $0["id"] as? String }.filter { seen.insert($0).inserted }
      let limited = Array(refs.prefix(section.limit ?? refs.count))
      await withTaskGroup(of: (Int, DiscoverMarketToken?).self) { group in
        var next = 0
        for _ in 0..<min(4, limited.count) {
          let index = next
          next += 1
          group.addTask { (index, await Self.fetchToken(limited[index])) }
        }
        var values: [(Int, DiscoverMarketToken)] = []
        while let (index, token) = await group.next() {
          if let token {
            values.append((index, token))
            tokens[placement] = values.sorted { $0.0 < $1.0 }.map { $0.1 }
          }
          if next < limited.count {
            let index = next
            next += 1
            group.addTask { (index, await Self.fetchToken(limited[index])) }
          }
        }
        if values.isEmpty { tokens[placement] = [] }
      }
    }
    _ = await perpLoad
    _ = await predictionLoad
  }

  private func loadPerps() async {
    let allSections: [DiscoverSurfaceNode] = tabs.flatMap { $0.items ?? [] }
    let marketDisplays: Set<String> = ["market_pill.carousel", "market_tile.carousel", "market_cell.list"]
    let sections = allSections.filter { section in
      guard let display = section.display else { return false }
      return marketDisplays.contains(display)
    }
    var snapshots: [String: PerpsMarketSnapshot] = [:]
    for section in sections {
      guard let placement = section.placement,
            let fields = try? await FirestoreClient().document("placements/\(placement)"),
            fields["version"] as? Int == 2, fields["source"] as? String == "hyperliquid",
            let items = fields["items"] as? [[String: Any]] else { continue }
      placementSources[placement] = "hyperliquid"
      if tokens[placement]?.isEmpty == true { tokens.removeValue(forKey: placement) }
      let refs = items.compactMap { $0["id"] as? String }
      for ref in refs {
        let dex = ref.contains(":") ? String(ref.prefix { $0 != ":" }) : ""
        if snapshots[dex] == nil {
          snapshots[dex] = try? await HyperliquidInfoClient().request(["type": "metaAndAssetCtxs", "dex": dex])
        }
      }
      let markets = refs.compactMap { ref -> PerpsMarket? in
        let dex = ref.contains(":") ? String(ref.prefix { $0 != ":" }) : ""
        guard let snapshot = snapshots[dex],
              let index = snapshot.meta.universe.firstIndex(where: { $0.name == ref }),
              index < snapshot.contexts.count else { return nil }
        return PerpsMarket(dex: dex, asset: snapshot.meta.universe[index], context: snapshot.contexts[index], metadata: nil)
      }
      let ids = markets.map { $0.symbol.lowercased() + ":1337" }.joined(separator: ",")
      let response: PerpsTokensResponse? = try? await PlatformClient().get("/tokens/GetTokens", query: [URLQueryItem(name: "tokenIds", value: ids)])
      perps[placement] = markets.map { market in
        PerpsMarket(dex: market.dex, asset: market.asset, context: market.context,
                    metadata: response?.result[market.symbol.lowercased() + ":1337"])
      }
    }
  }

  // predictionsPlacementStore.ts:60-74 and polymarketEventsStore.ts:228-241.
  private func loadPredictions() async {
    let allSections: [DiscoverSurfaceNode] = tabs.flatMap { $0.items ?? [] }
    let sections = allSections.filter { $0.display == "prediction_tile_widget.carousel" }
    for section in sections {
      guard let placement = section.placement,
            let fields = try? await FirestoreClient().document("placements/\(placement)"),
            fields["version"] as? Int == 2, fields["source"] as? String == "polymarket",
            let items = fields["items"] as? [[String: Any]] else { continue }
      let refs = items.compactMap { $0["id"] as? String }
      var components = URLComponents(string: "https://gamma-api.polymarket.com/events")
      components?.queryItems = [URLQueryItem(name: "limit", value: String(refs.count))] + refs.map { URLQueryItem(name: "id", value: $0) }
      guard let url = components?.url,
            let (data, response) = try? await URLSession.shared.data(from: url),
            (response as? HTTPURLResponse)?.statusCode == 200,
            let events = try? JSONDecoder().decode([PolymarketEvent].self, from: data) else { continue }
      let byID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
      predictions[placement] = refs.compactMap { byID[$0] }.filter {
        $0.closed != true && $0.ended != true && ($0.markets ?? []).contains { $0.active != false && $0.closed != true }
      }
    }
  }

  nonisolated private static func fetchToken(_ ref: String) async -> DiscoverMarketToken? {
    let parts = ref.split(separator: ":")
    guard parts.count == 2, let chain = Int(parts[1]), let url = URL(string: Env.metadataGraphQLURL) else { return nil }
    let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { name symbol decimals iconUrl price { value relativeChange24h } priceCharts { day { points } } } }"
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let variables: [String: Any] = ["address": String(parts[0]), "chainId": chain, "currency": NativeCurrency.selected.code]
    let body: [String: Any] = ["query": query, "operationName": "externalToken", "variables": variables]
    request.httpBody = try? JSONSerialization.data(withJSONObject: body)
    guard let (data, response) = try? await URLSession.shared.data(for: request),
          (response as? HTTPURLResponse)?.statusCode == 200,
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let payload = object["data"] as? [String: Any], let token = payload["token"] as? [String: Any],
          let name = token["name"] as? String, let symbol = token["symbol"] as? String,
          let decimals = token["decimals"] as? Int else { return nil }
    let price = token["price"] as? [String: Any] ?? [:]
    func number(_ value: Any?) -> Double { (value as? NSNumber)?.doubleValue ?? Double(value as? String ?? "") ?? 0 }
    let charts = token["priceCharts"] as? [String: Any]
    let day = charts?["day"] as? [String: Any]
    let points = (day?["points"] as? [[Double]] ?? []).compactMap { $0.count > 1 ? $0[1] : nil }
    return DiscoverMarketToken(id: ref, address: String(parts[0]), chainId: chain, name: name, symbol: symbol, decimals: decimals,
      iconURL: (token["iconUrl"] as? String).flatMap(URL.init(string:)), price: number(price["value"]), change: number(price["relativeChange24h"]), points: points)
  }
}
