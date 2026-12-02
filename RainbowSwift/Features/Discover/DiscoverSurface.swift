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
  let destination: [String]?
  let items: [DiscoverSurfaceNode]?

  init?(_ fields: [String: Any]) {
    guard let id = fields["id"] as? String, !id.isEmpty,
          Self.isEnabled(fields["enabled"]) else { return nil }
    self.id = id
    label = fields["label"] as? String ?? id
    display = fields["display"] as? String
    placement = fields["placement"] as? String
    limit = fields["limit"] as? Int
    destination = fields["destination"] as? [String]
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
// tokenLineChartsStore.ts:15-16,85-98; downsampleCompactLineChartData.ts:27-60.
struct DiscoverChartPoint: Hashable, Sendable {
  let time: Double
  let price: Double

  static func tokenPoints(_ raw: [[Double]]) -> [DiscoverChartPoint] {
    let points = raw.compactMap { point -> DiscoverChartPoint? in
      guard point.count >= 2, point[0].isFinite, point[1].isFinite else { return nil }
      let seconds = point[0] > 1_000_000_000_000 ? floor(point[0] / 1000) : point[0]
      return DiscoverChartPoint(time: seconds, price: Double(Float(point[1])))
    }
    guard points.count > 24 else { return points }
    let last = points.count - 1
    var result = [points[0]]
    for index in 1..<23 {
      let start = index * last / 23
      let end = max(start + 1, (index + 1) * last / 23)
      let bucket = points[start...min(end, last - 1)]
      let count = Double(bucket.count)
      result.append(DiscoverChartPoint(time: (bucket.reduce(0) { $0 + $1.time } / count).rounded(),
                                       price: Double(Float(bucket.reduce(0) { $0 + $1.price } / count))))
    }
    result.append(points[last])
    return result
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
  let priceUpdatedAt: Double
  let change: Double
  let points: [DiscoverChartPoint]

  func walletAsset(networks: [Int: BackendNetwork]) -> WalletAsset {
    let asset = PlatformAsset(address: address, chainId: LossyInt(chainId), name: name, symbol: symbol,
      decimals: decimals, type: nil, iconUrl: iconURL?.absoluteString, network: nil, verified: true,
      transferable: nil, probableSpam: nil, mainnetAddress: nil, colors: nil, price: nil, networks: nil)
    return WalletAsset(UserAsset(asset: asset, quantity: "0", updatedAt: nil, value: "0", smallBalance: nil), networks: networks)
  }
}

private enum DiscoverTabPolicy {
  // discoverSurfaceTransforms.ts removes the retired Sports tab, including cached surfaces.
  static func includes(_ tab: DiscoverSurfaceNode) -> Bool {
    tab.id != "sports" && !(tab.items ?? []).isEmpty
  }
}

private enum DiscoverPlacementKind {
  case market, prediction, other

  init(_ display: String?) {
    switch display {
    case "market_cell.list", "market_pill.carousel", "market_tile.carousel", "market_tile.grid":
      self = .market
    case "prediction_tile_widget.carousel", "prediction_tile.carousel", "prediction_tile.grid",
         "prediction_event_card.carousel", "prediction_event_card.list":
      self = .prediction
    default:
      self = .other
    }
  }
}

enum DiscoverLoadState {
  case idle, loading, loaded, invalid
  case failed(String)
}

@MainActor @Observable final class DiscoverSurfaceStore {
  var tabs: [DiscoverSurfaceNode] = {
    guard let data = Preference<Data?>.discoverSurface.value else { return [] }
    return ((try? JSONDecoder().decode([DiscoverSurfaceNode].self, from: data)) ?? []).filter(DiscoverTabPolicy.includes)
  }()
  var tokens: [String: [DiscoverMarketToken]] = [:]
  /// Placement refs per perps placement; items resolve against PerpsStore (see `perpItems`).
  private var perpsRefs: [String: [String]] = [:]
  var predictions: [String: [PolymarketEvent]] = [:]
  var placementSources: [String: String] = [:]
  private(set) var surfaceState: DiscoverLoadState = .idle
  private(set) var placementStates: [String: DiscoverLoadState] = [:]
  @ObservationIgnored private var nonemptyPerpsPlacements: Set<String> = []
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

  /// RN perpsPlacementStore.ts:18-36: refs resolve against the markets store, so the items are nil (skeleton) while
  /// the first markets load runs and empty (section hidden) once it ends without them, e.g. when GetTokens fails.
  func perpItems(_ placement: String) -> [PerpsMarket]? {
    guard let refs = perpsRefs[placement] else { return nil }
    let store = PerpsStore.shared
    let items = refs.compactMap { ref in store.markets.first { $0.symbol == ref } }
    if items.isEmpty, !refs.isEmpty, store.markets.isEmpty, store.isLoadingMarkets { return nil }
    return items
  }

  func refresh() async {
    if let loadingTask { await loadingTask.value }
    await fetchContent(force: true)
    if RemoteConfigStore.shared.bool("perps_enabled"),
       tabs.contains(where: { tab in
         (tab.items ?? []).contains { section in
           section.placement.map { nonemptyPerpsPlacements.contains($0) } ?? false
         }
       }) {
      await PerpsStore.shared.refreshMarkets(force: true)
    }
  }

  // predictionsPlacementStore.ts:28-39 refreshes configured events every two minutes.
  func refreshPredictionPlacements() async {
    let sections = tabs.flatMap { $0.items ?? [] }.filter {
      DiscoverPlacementKind($0.display) == .prediction && $0.placement != nil
    }
    await withTaskGroup(of: Void.self) { group in
      for section in sections {
        group.addTask { @MainActor in await self.loadPlacement(section, force: false) }
      }
    }
  }

  private func loadContent() async {
    await fetchContent()
  }

  private func fetchContent(force: Bool = false) async {
    surfaceState = .loading
    do {
      let fields = try await FirestoreClient().document("surfaces/discover", force: force)
      if let nodes = fields["items"] as? [[String: Any]] {
        let fetched = nodes.compactMap(DiscoverSurfaceNode.init).filter(DiscoverTabPolicy.includes)
        tabs = fetched
        if let data = try? JSONEncoder().encode(fetched) {
          Preference<Data?>.discoverSurface.set(data)
        }
        surfaceState = .loaded
      } else {
        surfaceState = .invalid
      }
    } catch {
      surfaceState = .failed(String(describing: error))
    }
    let sections = tabs.flatMap { $0.items ?? [] }
    await withTaskGroup(of: Void.self) { group in
      for section in sections where section.placement != nil {
        group.addTask { @MainActor in
          await self.loadPlacement(section, force: force)
        }
      }
    }
  }

  private func loadPlacement(_ section: DiscoverSurfaceNode, force: Bool) async {
    guard let placement = section.placement else { return }
    placementStates[placement] = .loading
    defer {
      if let placement = section.placement {
        if DiscoverPlacementKind(section.display) == .market,
           tokens[placement] == nil, perpsRefs[placement] == nil {
          if placementSources[placement] == "hyperliquid" { perpsRefs[placement] = [] }
          else { tokens[placement] = [] }
        } else if DiscoverPlacementKind(section.display) == .prediction, predictions[placement] == nil {
          predictions[placement] = []
        }
      }
    }
    let fields: [String: Any]
    do {
      fields = try await FirestoreClient().document("placements/\(placement)", force: force)
    } catch {
      placementStates[placement] = .failed(String(describing: error))
      return
    }
    guard fields["version"] as? Int == 2,
          let source = fields["source"] as? String,
          let items = fields["items"] as? [[String: Any]] else {
      placementStates[placement] = .invalid
      return
    }
    placementStates[placement] = .loaded
    placementSources[placement] = source
    if source == "hyperliquid" && !items.isEmpty {
      nonemptyPerpsPlacements.insert(placement)
    } else {
      nonemptyPerpsPlacements.remove(placement)
    }
    let refs = items.compactMap { $0["id"] as? String }

    if source == "rainbow", fields["type"] as? String == "token",
       DiscoverPlacementKind(section.display) == .market {
      perpsRefs.removeValue(forKey: placement)
      var seen = Set<String>()
      let unique = refs.filter { seen.insert($0).inserted }
      // tokensPlacementStore.ts:44,129-142 limits metadata requests to four and keeps successful refs in order.
      var values: [(Int, DiscoverMarketToken)] = []
      await withTaskGroup(of: (Int, DiscoverMarketToken?).self) { group in
        var next = 0
        for _ in 0..<min(4, unique.count) {
          let index = next
          next += 1
          group.addTask { (index, await Self.fetchToken(unique[index])) }
        }
        while let (index, token) = await group.next() {
          if let token { values.append((index, token)) }
          if next < unique.count {
            let index = next
            next += 1
            group.addTask { (index, await Self.fetchToken(unique[index])) }
          }
        }
      }
      tokens[placement] = values.sorted { $0.0 < $1.0 }.map { $0.1 }
    } else if source == "hyperliquid",
              DiscoverPlacementKind(section.display) == .market {
      guard RemoteConfigStore.shared.bool("perps_enabled") else { return }
      tokens.removeValue(forKey: placement)
      perpsRefs[placement] = refs
      await PerpsStore.shared.refreshMarkets()
    } else if source == "polymarket", DiscoverPlacementKind(section.display) == .prediction {
      var components = URLComponents(string: "https://gamma-api.polymarket.com/events")
      components?.queryItems = [URLQueryItem(name: "version", value: "v1"), URLQueryItem(name: "version", value: "v2"), URLQueryItem(name: "limit", value: String(refs.count))] + refs.map { URLQueryItem(name: "id", value: $0) }
      guard let url = components?.url else {
        placementStates[placement] = .invalid
        return
      }
      let data: Data
      do {
        // polymarketEventsStore.ts:228-240 uses the query store's retry policy and 30s timeout.
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        data = try await QueryRetry.run {
          let (responseData, response) = try await URLSession.shared.data(for: request)
          guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
          }
          return responseData
        }
      } catch {
        guard !Task.isCancelled else { return }
        placementStates[placement] = .failed(String(describing: error))
        return
      }
      guard let events = try? JSONDecoder().decode([PolymarketEvent].self, from: data) else {
        placementStates[placement] = .invalid
        return
      }
      let byID = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
      predictions[placement] = refs.compactMap { byID[$0] }.filter {
        $0.closed != true && $0.ended != true && ($0.markets ?? []).contains {
          let resolution = $0.version == "v2" ? $0.resolutionStatus : (($0.version == nil || $0.version == "v1") && $0.umaResolutionStatus == "resolved" ? "resolved" : nil)
          return $0.active != false && $0.closed != true && resolution != "resolved" && resolution != "inactive"
        }
      }
    } else {
      placementStates[placement] = .invalid
    }
  }

  nonisolated private static let tokenQuery = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { name symbol decimals iconUrl price { value relativeChange24h updatedAt } priceCharts { day { points } } } }"

  nonisolated private static func fetchToken(_ ref: String) async -> DiscoverMarketToken? {
    let parts = ref.split(separator: ":")
    guard parts.count == 2, let chain = Int(parts[1]) else { return nil }
    let address = String(parts[0])
    // externalAssetsQuery.ts:69-77 and getFetchRequester.ts:89-95 use the GET metadata client.
    let variables: [String: Any] = ["address": address, "chainId": chain, "currency": NativeCurrency.selected.code]
    guard let data = try? JSONSerialization.data(withJSONObject: variables),
          let encodedVariables = String(data: data, encoding: .utf8),
          var components = URLComponents(string: Env.metadataGraphQLURL) else { return nil }
    components.queryItems = [
      URLQueryItem(name: "query", value: tokenQuery),
      URLQueryItem(name: "variables", value: encodedVariables),
      URLQueryItem(name: "operationName", value: "externalToken"),
    ]
    guard let url = components.url else { return nil }
    var request = URLRequest(url: url)
    // rainbowFetch.ts:25 bounds metadata requests to 30 seconds.
    request.timeoutInterval = 30
    request.setValue("Bearer \(Env.metadataGraphQLAPIKey)", forHTTPHeaderField: "Authorization")
    guard let (responseData, response) = try? await URLSession.shared.data(for: request),
          let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
          let envelope = (try? JSONSerialization.jsonObject(with: responseData)) as? [String: Any],
          let payload = envelope["data"] as? [String: Any],
          let token = payload["token"] as? [String: Any] else { return nil }
    return parseToken(token, ref: ref, chain: chain, address: address)
  }

  nonisolated private static func parseToken(_ token: [String: Any], ref: String, chain: Int, address: String) -> DiscoverMarketToken? {
    guard let name = token["name"] as? String, let symbol = token["symbol"] as? String,
          let decimals = token["decimals"] as? Int else { return nil }
    let price = token["price"] as? [String: Any] ?? [:]
    func number(_ value: Any?) -> Double { (value as? NSNumber)?.doubleValue ?? Double(value as? String ?? "") ?? 0 }
    let charts = token["priceCharts"] as? [String: Any]
    let day = charts?["day"] as? [String: Any]
    let points = DiscoverChartPoint.tokenPoints(day?["points"] as? [[Double]] ?? [])
    return DiscoverMarketToken(id: ref, address: address, chainId: chain, name: name, symbol: symbol, decimals: decimals,
      iconURL: (token["iconUrl"] as? String).flatMap(URL.init(string:)), price: number(price["value"]), priceUpdatedAt: number(price["updatedAt"]), change: number(price["relativeChange24h"]), points: points)
  }
}
