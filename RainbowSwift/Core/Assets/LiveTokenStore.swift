import SwiftUI
import Observation

// Port of src/state/liveTokens/fetchLiveTokens.ts and liveTokensStore.ts.
@MainActor @Observable final class LiveTokenStore {
  struct Quote: Decodable {
    struct Change: Decodable {
      let change1hPct: String
      let change24hPct: String
    }
    struct MarketData: Decodable {
      let circulatingMarketCap: String?
    }
    struct Reliability: Decodable {
      struct Metadata: Decodable {
        let liquidityCap: String?
      }
      let status: String?
      let metadata: Metadata?
    }
    let price: String
    let midPrice: String?
    let updateTime: String?
    let change: Change
    let marketData: MarketData?
    let reliability: Reliability?
    let updatedAt: Date?

    private enum CodingKeys: String, CodingKey {
      case price, midPrice, updateTime, change, marketData, reliability
    }

    init(price: String, midPrice: String?, updateTime: String?, change: Change,
         marketData: MarketData?, reliability: Reliability?) {
      self.price = price
      self.midPrice = midPrice
      self.updateTime = updateTime
      self.change = change
      self.marketData = marketData
      self.reliability = reliability
      self.updatedAt = updateTime.flatMap { Self.standardFormatter.date(from: $0) ?? Self.fractionalFormatter.date(from: $0) }
    }

    init(from decoder: Decoder) throws {
      let values = try decoder.container(keyedBy: CodingKeys.self)
      self.init(price: try values.decode(String.self, forKey: .price),
                midPrice: try values.decodeIfPresent(String.self, forKey: .midPrice),
                updateTime: try values.decodeIfPresent(String.self, forKey: .updateTime),
                change: try values.decode(Change.self, forKey: .change),
                marketData: try values.decodeIfPresent(MarketData.self, forKey: .marketData),
                reliability: try values.decodeIfPresent(Reliability.self, forKey: .reliability))
    }

    private static let standardFormatter = ISO8601DateFormatter()
    private static let fractionalFormatter: ISO8601DateFormatter = {
      let formatter = ISO8601DateFormatter()
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      return formatter
    }()

    func walletValue(amount: Decimal) -> Decimal? {
      guard reliability?.status == "PRICE_RELIABILITY_STATUS_TRUSTED",
            let price = Decimal(string: price) else { return nil }
      let value = amount * price
      guard let capString = reliability?.metadata?.liquidityCap,
            let cap = Decimal(string: capString) else { return value }
      return min(value, cap)
    }

    var value: Double? { Double(midPrice ?? price) }
    var hourChange: Double? { Double(change.change1hPct) }
    var dayChange: Double? { Double(change.change24hPct) }
  }

  enum Route: Hashable {
    case wallet, discover, expandedAsset, spotPnl, perps, perpsFast, predictionEvent, other
  }

  static let shared = LiveTokenStore()
  // Other stores use the same RN default stale time.
  static let refreshInterval: Duration = .seconds(5)
  private struct Response: Decodable { let result: [String: Quote]? }
  private(set) var tokens: [String: Quote] = [:]
  @Observable final class TokenEntry {
    var quote: Quote?
    init(_ quote: Quote?) { self.quote = quote }
  }
  @ObservationIgnored private var entries: [String: TokenEntry] = [:]

  func quote(for tokenID: String) -> Quote? {
    let id = tokenID.lowercased()
    if let entry = entries[id] { return entry.quote }
    let entry = TokenEntry(nil)
    entries[id] = entry
    return entry.quote
  }

  private func setQuote(_ quote: Quote, for id: String) {
    tokens[id] = quote
    if let entry = entries[id] { entry.quote = quote }
    else { entries[id] = TokenEntry(quote) }
  }
  private var counts: [Route: [String: Int]] = [:]
  private var tab: RainbowTab = .wallet
  private var sheetID: String?
  private var active = false
  private var currency = NativeCurrency.selected.code
  private var polling: Task<Void, Never>?
  private var generation = 0
  private var perpsFast = false

  private init() {}

  func subscribe(route: Route, tokenId: String) -> () -> Void {
    let id = tokenId.lowercased()
    replaceSubscribedTokens(route: route, previous: [], next: [id])
    var cancelled = false
    return { [weak self] in
      guard !cancelled else { return }
      cancelled = true
      self?.replaceSubscribedTokens(route: route, previous: [id], next: [])
    }
  }

  // liveTokensStore.ts:35-64,102-109: each list owns its own set of references.
  func replaceSubscribedTokens(route: Route, previous: Set<String>, next: Set<String>) {
    let previous = Set(previous.map { $0.lowercased() })
    let next = Set(next.map { $0.lowercased() })
    let beforeRoute = activeRoute
    let before = activeIDs
    for id in next.subtracting(previous) { counts[route, default: [:]][id, default: 0] += 1 }
    for id in previous.subtracting(next) {
      guard let count = counts[route]?[id] else { continue }
      if count == 1 { counts[route]?[id] = nil }
      else { counts[route]?[id] = count - 1 }
    }
    if beforeRoute != activeRoute || before != activeIDs { restart() }
  }

  func updateEnvironment(tab: RainbowTab, sheetID: String?, active: Bool, currency: String) {
    let oldRoute = activeRoute
    let changedCurrency = self.currency != currency
    let changedActivity = self.active != active
    self.tab = tab
    self.sheetID = sheetID
    self.active = active
    self.currency = currency
    if changedCurrency {
      tokens.removeAll()
      for entry in entries.values { entry.quote = nil }
    }
    if oldRoute != activeRoute || changedCurrency || changedActivity { restart() }
  }

  func setPerpsFast(_ fast: Bool) {
    guard perpsFast != fast else { return }
    let previous = activeRoute
    perpsFast = fast
    if previous != activeRoute { restart() }
  }
  // liveTokensStore.ts:84-87: local pan-modal asset/PnL and perps sheets override the selected
  // tab; app-router sheets override tabs, with the perps navigator as its own route.
  private var activeRoute: Route {
    if !(counts[.perpsFast] ?? [:]).isEmpty { return .perpsFast }
    if !(counts[.predictionEvent] ?? [:]).isEmpty { return .predictionEvent }
    if sheetID == nil || sheetID == "airdrops-sheet" {
      if !(counts[.spotPnl] ?? [:]).isEmpty { return .spotPnl }
      if !(counts[.expandedAsset] ?? [:]).isEmpty { return .expandedAsset }
      if !(counts[.perps] ?? [:]).isEmpty { return perpsFast ? .perpsFast : .perps }
      if sheetID != nil { return .other }
      switch tab {
      case .wallet: return .wallet
      case .discover: return .discover
      default: return .other
      }
    }
    return sheetID == "perps-navigator" ? (perpsFast ? .perpsFast : .perps) : .other
  }

  private var activeIDs: [String] { (counts[activeRoute] ?? [:]).keys.sorted() }

  private func restart() {
    generation += 1
    let currentGeneration = generation
    polling?.cancel()
    guard active, !activeIDs.isEmpty else { polling = nil; return }
    let ids = activeIDs
    let currency = currency
    let interval: Duration = activeRoute == .perpsFast || activeRoute == .predictionEvent ? .seconds(2) : Self.refreshInterval
    polling = Task {
      let suffix = ":\(PerpsDepositExecution.hypercoreChainID)"
      let hyperIDs = ids.filter { $0.hasSuffix(suffix) || $0.hasSuffix(":hl") }
      // polymarketAdapter.ts:20-49 partitions CLOB token IDs by price type.
      let polymarketIDs = ids.filter { id in
        ["buy", "sell", "midpoint"].contains { id.hasSuffix(":polymarket:\($0)") }
      }
      let regularIDs = ids.filter { !hyperIDs.contains($0) && !polymarketIDs.contains($0) }
      // liveTokensStore.ts:81 throttles parameter changes by 250 ms.
      do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
      while !Task.isCancelled {
        // fetchLiveTokens.ts:38-63 and hyperliquidAdapter.ts:10-33: use market mids for Hyperliquid.
        for id in hyperIDs {
          let symbol = String(id.dropLast(id.hasSuffix(":hl") ? 3 : suffix.count))
          if let market = PerpsStore.shared.markets.first(where: { $0.symbol.lowercased() == symbol }) {
            let previous = Double(market.context.prevDayPx) ?? 0
            let current = Double(market.price) ?? 0
            let dayChange = previous > 0 ? (current - previous) / previous * 100 : 0
            setQuote(Quote(price: market.price, midPrice: market.context.midPx,
                           updateTime: ISO8601DateFormatter().string(from: Date()),
                           change: Quote.Change(change1hPct: "0", change24hPct: String(dayChange)),
                           marketData: .init(circulatingMarketCap: "0"),
                           reliability: .init(status: "PRICE_RELIABILITY_STATUS_TRUSTED",
                                              metadata: .init(liquidityCap: "1000000000"))), for: id)
          }
        }
        if !polymarketIDs.isEmpty {
          await fetchPolymarketPrices(polymarketIDs, generation: currentGeneration)
          guard !Task.isCancelled, generation == currentGeneration else { return }
        }
        if !regularIDs.isEmpty {
          do {
            let response: Response = try await PlatformClient().get("/prices/GetCurrentPrices", query: [
              URLQueryItem(name: "tokenIds", value: regularIDs.joined(separator: ",")),
              URLQueryItem(name: "currency", value: currency)
            ])
            guard !Task.isCancelled, generation == currentGeneration else { return }
            if let result = response.result {
              for (id, quote) in result { setQuote(quote, for: id.lowercased()) }
            }
          } catch { if Task.isCancelled { return } }
        }
        // liveTokensStore.ts:117-125: perps new-position/close and prediction event routes use 2s.
        do { try await Task.sleep(for: interval) } catch { return }
      }
    }
  }

  // src/state/liveTokens/polymarketAdapter.ts:34-85 batches side prices and midpoints separately.
  private func fetchPolymarketPrices(_ ids: [String], generation: Int) async {
    let parsed: [(id: String, token: String, type: String)] = ids.compactMap { id in
      guard let range = id.range(of: ":polymarket:", options: .backwards) else { return nil }
      return (id, String(id[..<range.lowerBound]), String(id[range.upperBound...]))
    }
    let sides = parsed.filter { $0.type != "midpoint" }
    let midpoints = parsed.filter { $0.type == "midpoint" }
    do {
      var sidePrices: [String: [String: String]] = [:]
      var midpointPrices: [String: String] = [:]
      if !sides.isEmpty {
        var request = URLRequest(url: URL(string: "https://clob.polymarket.com/prices")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: sides.map {
          ["token_id": $0.token, "side": $0.type.uppercased()]
        })
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse).map({ 200..<300 ~= $0.statusCode }) == true else { throw URLError(.badServerResponse) }
        sidePrices = try JSONDecoder().decode([String: [String: String]].self, from: data)
      }
      if !midpoints.isEmpty {
        var request = URLRequest(url: URL(string: "https://clob.polymarket.com/midpoints")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: midpoints.map { ["token_id": $0.token] })
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse).map({ 200..<300 ~= $0.statusCode }) == true else { throw URLError(.badServerResponse) }
        midpointPrices = try JSONDecoder().decode([String: String].self, from: data)
      }
      guard !Task.isCancelled, self.generation == generation else { return }
      for item in parsed {
        let midpoint = midpointPrices[item.token]
        guard let price = sidePrices[item.token]?[item.type.uppercased()] ?? midpoint, !price.isEmpty else { continue }
        setQuote(Quote(price: price, midPrice: midpoint, updateTime: ISO8601DateFormatter().string(from: Date()),
                       change: .init(change1hPct: "0", change24hPct: "0"),
                       marketData: .init(circulatingMarketCap: "0"),
                       reliability: .init(status: "PRICE_RELIABILITY_STATUS_TRUSTED",
                                          metadata: .init(liquidityCap: "1000000000"))), for: item.id)
      }
    } catch {
      if !Task.isCancelled { Log.warn("[polymarket] live prices failed: \(error.localizedDescription)") }
    }
  }
}

private struct LiveTokenSubscription: ViewModifier {
  let tokenIDs: Set<String>
  let route: LiveTokenStore.Route
  @Environment(AppRouter.self) private var router
  @Environment(\.scenePhase) private var scenePhase
  @AppStorage(.nativeCurrency) private var currency: String
  @State private var subscribed: Set<String> = []

  private var environmentKey: String {
    "\(router.selectedTab.rawValue)|\(router.sheet?.id ?? "")|\(scenePhase)|\(currency)"
  }
  private func updateEnvironment() {
    LiveTokenStore.shared.updateEnvironment(tab: router.selectedTab, sheetID: router.sheet?.accessibilityIdentifier,
                                            active: scenePhase == .active, currency: currency)
  }
  func body(content: Content) -> some View {
    content
      .onAppear {
        updateEnvironment()
        LiveTokenStore.shared.replaceSubscribedTokens(route: route, previous: subscribed, next: tokenIDs)
        subscribed = tokenIDs
      }
      .onChange(of: tokenIDs) { _, next in
        LiveTokenStore.shared.replaceSubscribedTokens(route: route, previous: subscribed, next: next)
        subscribed = next
      }
      .onChange(of: environmentKey) { _, _ in updateEnvironment() }
      .onDisappear {
        LiveTokenStore.shared.replaceSubscribedTokens(route: route, previous: subscribed, next: [])
        subscribed = []
      }
  }
}

extension View {
  func liveTokenSubscription(tokenId: String, route: LiveTokenStore.Route) -> some View {
    modifier(LiveTokenSubscription(tokenIDs: [tokenId], route: route))
  }

  func liveTokenSubscription(tokenIDs: Set<String>, route: LiveTokenStore.Route) -> some View {
    modifier(LiveTokenSubscription(tokenIDs: tokenIDs, route: route))
  }
}
