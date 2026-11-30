// Port of src/features/perps/stores/hyperliquidMarketsStore.ts
import Foundation
import Observation

struct PerpsMarketMeta: Decodable {
  struct Asset: Decodable {
    let name: String
    let szDecimals: Int
    let maxLeverage: Int
    let marginTableId: Int?
    let isDelisted: Bool?
  }
  struct MarginTier: Decodable {
    let lowerBound: String
    let maxLeverage: Int
  }
  struct MarginTable: Decodable {
    struct Value: Decodable { let marginTiers: [MarginTier] }
    let id: Int
    let value: Value
    init(from decoder: Decoder) throws {
      var values = try decoder.unkeyedContainer()
      id = try values.decode(Int.self)
      value = try values.decode(Value.self)
    }
  }
  let universe: [Asset]
  let collateralToken: Int?
  let marginTables: [MarginTable]?
}

struct PerpsMarketContext: Decodable {
  let funding: String
  let openInterest: String
  let prevDayPx: String
  let dayNtlVlm: String
  let markPx: String
  var midPx: String?
}

struct PerpsMarketSnapshot: Decodable {
  let meta: PerpsMarketMeta
  let contexts: [PerpsMarketContext]

  init(from decoder: Decoder) throws {
    var container = try decoder.unkeyedContainer()
    meta = try container.decode(PerpsMarketMeta.self)
    contexts = try container.decode([PerpsMarketContext].self)
    guard container.isAtEnd, meta.universe.count == contexts.count else {
      throw DecodingError.dataCorruptedError(in: container, debugDescription: "Market metadata and contexts do not match")
    }
  }
}

struct PerpsTokenMetadata: Decodable {
  struct Colors: Decodable {
    let color: String?
    let fallbackColor: String
    let shadowColor: String
  }
  let id: String
  let address: String
  let name: String
  let symbol: String
  let colors: Colors
  let iconUrl: String?
}

struct PerpsTokensResponse: Decodable {
  let result: [String: PerpsTokenMetadata]
}

struct PerpsMarket: Identifiable {
  let dex: String
  let asset: PerpsMarketMeta.Asset
  var context: PerpsMarketContext
  let metadata: PerpsTokenMetadata?
  var marginTiers: [PerpsMarketMeta.MarginTier] = []
  var id: String { dex + ":" + asset.name }
  var symbol: String { dex.isEmpty || asset.name.contains(":") ? asset.name : dex + ":" + asset.name }
  var price: String { context.midPx ?? context.markPx }
}

struct PerpsClearinghouse: Codable {
  struct Summary: Codable { let accountValue: String }
  struct PositionEntry: Codable {
    struct Position: Codable {
      struct Leverage: Codable { let type: String; let value: Int }
      struct Funding: Codable { let sinceOpen: String }
      let coin: String
      let szi: String
      let leverage: Leverage
      let liquidationPx: String?
      let entryPx: String?
      let positionValue: String
      let unrealizedPnl: String
      let returnOnEquity: String
      let marginUsed: String
      let cumFunding: Funding
    }
    let position: Position
  }
  let marginSummary: Summary
  let withdrawable: String
  let assetPositions: [PositionEntry]
}

struct PerpsSpotState: Codable {
  struct Balance: Codable { let coin: String; let total: String; let hold: String }
  let balances: [Balance]
}

struct PerpsCandle: Decodable, Identifiable {
  let t: Int64
  let T: Int64
  let s: String
  let i: String
  let o: String
  let c: String
  let h: String
  let l: String
  let v: String
  let n: Int
  var id: Int64 { t }
}

struct PerpsFill: Decodable, Identifiable {
  let coin: String
  let px: String
  let sz: String
  let side: String
  let time: Int64
  let startPosition: String
  let dir: String
  let closedPnl: String
  let hash: String
  let oid: Int64
  let tid: Int64
  let fee: String
  let cloid: String?
  /// types.ts:129 UserFill.liquidation; present only on liquidation fills (hlTradesStore.ts:177).
  let liquidation: Liquidation?
  struct Liquidation: Decodable {
    let liquidatedUser: String?
    let markPx: String?
    let method: String?
  }
  var id: Int64 { tid }
}

struct PerpsHistoricalOrder: Decodable {
  struct Order: Decodable {
    let coin: String
    let side: String
    let oid: Int64
    let origSz: String
    let orderType: String
    let isPositionTpsl: Bool
    let triggerPx: String
    let cloid: String?
  }
  let order: Order
  let status: String
}

struct PerpsOpenOrder: Decodable, Identifiable {
  let coin: String
  let side: String
  let oid: Int64
  let triggerPx: String
  let sz: String
  let origSz: String
  let limitPx: String
  let isPositionTpsl: Bool
  let orderType: String
  let triggerCondition: String
  let reduceOnly: Bool
  let tif: String?
  var id: Int64 { oid }
}

struct PerpsPortfolioPoint: Decodable {
  let time: Int64
  let value: String
  init(from decoder: Decoder) throws {
    var values = try decoder.unkeyedContainer()
    time = try values.decode(Int64.self)
    value = try values.decode(String.self)
  }
}

struct PerpsPortfolioPeriod: Decodable {
  struct History: Decodable {
    let accountValueHistory: [PerpsPortfolioPoint]
    let pnlHistory: [PerpsPortfolioPoint]
    let vlm: String
  }
  let period: String
  let history: History
  init(from decoder: Decoder) throws {
    var values = try decoder.unkeyedContainer()
    period = try values.decode(String.self)
    history = try values.decode(History.self)
  }
}

struct PerpsDex: Decodable { let name: String; let fullName: String? }

struct HyperliquidInfoClient {
  var session: URLSession = .shared
  let endpoint = URL(string: "https://api.hyperliquid.xyz/info")!

  func request<T: Decodable>(_ body: [String: Any], as type: T.Type = T.self) async throws -> T {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, response) = try await session.data(for: request)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
      throw URLError(.badServerResponse)
    }
    return try JSONDecoder().decode(T.self, from: data)
  }
}

enum PerpsMarketSortOrder: String, CaseIterable {
  case volume, change, price
}

enum PerpsChartRange: String, CaseIterable {
  case minute = "RESOLUTION_1_MIN", fiveMinutes = "RESOLUTION_5_MIN", fifteenMinutes = "RESOLUTION_15_MIN", hour = "RESOLUTION_60_MIN"
  case fourHours = "RESOLUTION_4_HR", twelveHours = "RESOLUTION_12_HR", day = "RESOLUTION_1_DAY", week = "RESOLUTION_7_DAY"
  var label: String {
    switch self {
    case .minute: "1M"; case .fiveMinutes: "5M"; case .fifteenMinutes: "15M"; case .hour: "1H"
    case .fourHours: "4H"; case .twelveHours: "12H"; case .day: "1D"; case .week: "1W"
    }
  }
  var seconds: Int64 {
    switch self {
    case .minute: 60; case .fiveMinutes: 300; case .fifteenMinutes: 900; case .hour: 3600
    case .fourHours: 14400; case .twelveHours: 43200; case .day: 86400; case .week: 604800
    }
  }
  var interval: String {
    switch self {
    case .minute: "1m"; case .fiveMinutes: "5m"; case .fifteenMinutes: "15m"; case .hour: "1h"
    case .fourHours: "4h"; case .twelveHours: "12h"; case .day: "1d"; case .week: "1w"
    }
  }
}

@MainActor @Observable final class PerpsStore {
  static let shared = PerpsStore()
  // RN candlestickStore.ts:49-51,545-546 uses a two-second Hyperliquid stale time and two-minute cache.
  let candleQuery = QueryCache<String, [PerpsCandle]>(staleTime: 2, cacheTime: 120)
  private(set) var markets: [PerpsMarket] = []
  var marketSortOrder = PerpsMarketSortOrder(rawValue: Preference<String>.perpsMarketSortOrder.value) ?? .volume {
    didSet { Preference<String>.perpsMarketSortOrder.set(marketSortOrder.rawValue) }
  }
  private(set) var accounts: [String: PerpsClearinghouse] = [:]
  private(set) var dexNames: [String: String] = [:]
  private(set) var spot: PerpsSpotState?
  private(set) var abstraction: String?
  private(set) var openOrders: [PerpsOpenOrder] = []
  private(set) var fills: [PerpsFill] = []
  private(set) var historicalOrders: [PerpsHistoricalOrder] = []
  private(set) var portfolio: [PerpsPortfolioPeriod] = []
  private(set) var isLoading = false
  private(set) var isLoadingMarkets = false
  private(set) var error: String?
  private let client: HyperliquidInfoClient
  private let platform: PlatformClient
  private var dexIDs: [String] = []
  private var loadedAddress: String?
  private var addressGeneration = 0
  @ObservationIgnored private var midPriceSubscribers: [UUID: Bool] = [:]
  @ObservationIgnored private var midPricePolling: Task<Void, Never>?
  @ObservationIgnored private var midPriceFast = false
  private struct CachedAccount: Codable {
    let accounts: [String: PerpsClearinghouse]
    let spot: PerpsSpotState?
    let abstraction: String?
  }

  var accountValue: Decimal? {
    if abstraction == "unifiedAccount" {
      guard let spot else { return nil }
      guard let usdc = spot.balances.first(where: { $0.coin == "USDC" }) else { return 0 }
      return Decimal(string: usdc.total, locale: Locale(identifier: "en_US_POSIX"))
    }
    guard abstraction != nil else { return nil }
    return accounts.values.reduce(Decimal.zero) {
      $0 + (Decimal(string: $1.marginSummary.accountValue, locale: Locale(identifier: "en_US_POSIX")) ?? 0)
    }
  }

  var availableBalance: Decimal? {
    var balance: Decimal
    if abstraction == "unifiedAccount" {
      guard let spot else { return nil }
      guard let usdc = spot.balances.first(where: { $0.coin == "USDC" }) else { return 0 }
      guard let total = Decimal(string: usdc.total, locale: Locale(identifier: "en_US_POSIX")),
            let hold = Decimal(string: usdc.hold, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
      balance = total - hold
    } else {
      guard abstraction != nil else { return nil }
      balance = accounts.values.reduce(Decimal.zero) {
        $0 + (Decimal(string: $1.withdrawable, locale: Locale(identifier: "en_US_POSIX")) ?? 0)
      }
    }
    // hyperliquidAccountStore.ts:54-57 uses safeMath.ts:559-565 to truncate to USD decimals.
    var truncated = Decimal()
    NSDecimalRound(&truncated, &balance, 2, balance < 0 ? .up : .down)
    return truncated
  }

  init(client: HyperliquidInfoClient = HyperliquidInfoClient(), platform: PlatformClient = PlatformClient()) {
    self.client = client
    self.platform = platform
    if let address = WalletDataCache.selectedAddress { restore(address: address) }
  }

  func restore(address: String) {
    guard loadedAddress?.caseInsensitiveCompare(address) != .orderedSame else { return }
    addressGeneration &+= 1
    loadedAddress = address
    let cached = WalletDataCache.load(CachedAccount.self, name: "perps", address: address, version: 1, maxAge: 24 * 60 * 60)
    accounts = cached?.accounts ?? [:]
    spot = cached?.spot
    abstraction = cached?.abstraction
    openOrders = []
    fills = []
    historicalOrders = []
    portfolio = []
  }

  private func discoverDexes() async throws -> [String] {
    let dexes: [PerpsDex?] = try await client.request(["type": "perpDexs"])
    var ids = dexes.compactMap { $0?.name }
    for defaultID in ["xyz", ""] where !ids.contains(defaultID) { ids.insert(defaultID, at: 0) }
    dexNames = Dictionary(dexes.compactMap { dex in
      guard let dex, let name = dex.fullName, !name.isEmpty else { return nil }
      return (dex.name, name)
    }, uniquingKeysWith: { first, _ in first })
    return ids
  }

  private func enrichedMarkets(ids: [String], snapshots: [String: PerpsMarketSnapshot]) async throws -> [PerpsMarket] {
    let unadorned = ids.flatMap { dex in
      guard let snapshot = snapshots[dex], snapshot.meta.collateralToken == 0 else { return [PerpsMarket]() }
      return zip(snapshot.meta.universe, snapshot.contexts).compactMap { asset, context in
        asset.isDelisted == true ? nil : PerpsMarket(dex: dex, asset: asset, context: context, metadata: nil, marginTiers: snapshot.meta.marginTables?.first(where: { $0.id == asset.marginTableId })?.value.marginTiers ?? [])
      }
    }
    let suffix = ":\(PerpsDepositExecution.hypercoreChainID)"
    let tokenIDs = unadorned.map { $0.symbol.lowercased() + suffix }.joined(separator: ",")
    let tokens: PerpsTokensResponse = try await platform.get("/tokens/GetTokens", query: [URLQueryItem(name: "tokenIds", value: tokenIDs)])
    return unadorned.map { market in
      PerpsMarket(dex: market.dex, asset: market.asset, context: market.context,
                  metadata: tokens.result[market.symbol.lowercased() + suffix], marginTiers: market.marginTiers)
    }
  }

  func refreshMarkets(force: Bool = false) async {
    guard force || markets.isEmpty else { return }
    isLoadingMarkets = true
    defer { isLoadingMarkets = false }
    do {
      let ids = try await discoverDexes()
      let snapshots = try await withThrowingTaskGroup(of: (String, PerpsMarketSnapshot).self) { group in
        for dex in ids {
          group.addTask { [client] in
            let snapshot: PerpsMarketSnapshot = try await client.request(["type": "metaAndAssetCtxs", "dex": dex])
            return (dex, snapshot)
          }
        }
        var result: [(String, PerpsMarketSnapshot)] = []
        for try await item in group { result.append(item) }
        return result
      }
      markets = try await enrichedMarkets(ids: ids, snapshots: Dictionary(uniqueKeysWithValues: snapshots))
      dexIDs = ids
      error = nil
    } catch {
      self.error = error.localizedDescription
    }
  }

  // src/state/liveTokens/liveTokensStore.ts:21-22,117-125: close/new-position use 2s; other routes use 5s.
  func subscribeMidPrices(fast: Bool) async {
    let id = UUID()
    midPriceSubscribers[id] = fast
    updateMidPricePolling()
    defer {
      midPriceSubscribers[id] = nil
      updateMidPricePolling()
    }
    while !Task.isCancelled {
      do { try await Task.sleep(for: .seconds(3600)) } catch { return }
    }
  }

  private func updateMidPricePolling() {
    let fast = midPriceSubscribers.values.contains(true)
    guard midPricePolling == nil || midPriceSubscribers.isEmpty || fast != midPriceFast else { return }
    midPricePolling?.cancel()
    midPricePolling = nil
    guard !midPriceSubscribers.isEmpty else { return }
    midPriceFast = fast
    midPricePolling = Task {
      while !Task.isCancelled {
        await refreshMidPrices()
        do { try await Task.sleep(for: fast ? .seconds(2) : .seconds(5)) } catch { return }
      }
    }
  }

  // Port of src/features/perps/stores/hyperliquidMarketsStore.ts:198-214,235-275.
  func refreshMidPrices() async {
    let dexes = Set(markets.map(\.dex))
    guard !dexes.isEmpty else { return }
    let responses = await withTaskGroup(of: (String, [String: String]?).self) { group in
      for dex in dexes {
        group.addTask { [client] in
          do {
            let mids: [String: String] = try await client.request(["type": "allMids", "dex": dex])
            return (dex, mids)
          } catch {
            if !Task.isCancelled { Log.warn("[perps] mid-price refresh failed for \(dex): \(error.localizedDescription)") }
            return (dex, nil)
          }
        }
      }
      var result: [String: [String: String]] = [:]
      for await (dex, mids) in group {
        if let mids { result[dex] = mids }
      }
      return result
    }
    guard !Task.isCancelled else { return }
    for index in markets.indices {
      let market = markets[index]
      guard let mids = responses[market.dex],
            let mid = mids[market.symbol] ?? mids[market.asset.name] else { continue }
      if market.context.midPx != mid {
        markets[index].context.midPx = mid
      }
    }
  }

  func refresh(address: String) async {
    restore(address: address)
    isLoading = true
    defer { isLoading = false }
    do {
      let ids = try await discoverDexes()
      async let mode: String = client.request(["type": "userAbstraction", "user": address])
      async let spotState: PerpsSpotState = client.request(["type": "spotClearinghouseState", "user": address])
      let snapshots = try await withThrowingTaskGroup(of: (String, PerpsMarketSnapshot, PerpsClearinghouse).self) { group in
        for dex in ids {
          group.addTask { [client] in
            async let market: PerpsMarketSnapshot = client.request(["type": "metaAndAssetCtxs", "dex": dex])
            async let account: PerpsClearinghouse = client.request(["type": "clearinghouseState", "dex": dex, "user": address])
            return try await (dex, market, account)
          }
        }
        var result: [(String, PerpsMarketSnapshot, PerpsClearinghouse)] = []
        for try await item in group { result.append(item) }
        return result
      }
      let newMode = try await mode
      let newSpot = try await spotState
      guard loadedAddress?.lowercased() == address.lowercased() else { return }
      let byDex = Dictionary(uniqueKeysWithValues: snapshots.map { ($0.0, $0.2) })
      accounts = byDex
      spot = newSpot
      abstraction = newMode
      WalletDataCache.save(CachedAccount(accounts: byDex, spot: newSpot, abstraction: newMode), name: "perps", address: address, version: 1)
      dexIDs = ids
      // RN hyperliquidAccountStore.ts:47 and hyperliquidMarketsStore.ts:59 fetch independently, so a failed
      // GetTokens enrichment leaves the account (balance, positions) applied.
      let enriched = try await enrichedMarkets(ids: ids, snapshots: Dictionary(uniqueKeysWithValues: snapshots.map { ($0.0, $0.1) }))
      guard loadedAddress?.lowercased() == address.lowercased() else { return }
      markets = enriched
      error = nil
    } catch {
      self.error = error.localizedDescription
    }
  }

  func refreshOrders(address: String) async throws {
    let generation = addressGeneration
    let orders = try await withThrowingTaskGroup(of: [PerpsOpenOrder].self) { group in
      for dex in dexIDs {
        group.addTask { [client] in
          try await client.request(["type": "frontendOpenOrders", "user": address, "dex": dex])
        }
      }
      var all: [PerpsOpenOrder] = []
      for try await orders in group { all.append(contentsOf: orders) }
      return all
    }
    // RN hlOpenOrdersStore.ts:86-93 keys the query by the active address.
    guard !Task.isCancelled, generation == addressGeneration,
          loadedAddress?.caseInsensitiveCompare(address) == .orderedSame,
          WalletDataCache.selectedAddress?.caseInsensitiveCompare(address) == .orderedSame else { return }
    openOrders = orders
  }

  func refreshHistory(address: String) async throws {
    let generation = addressGeneration
    async let newFills: [PerpsFill] = client.request(["type": "userFills", "user": address, "aggregateByTime": true])
    async let newOrders: [PerpsHistoricalOrder] = client.request(["type": "historicalOrders", "user": address])
    let (fills, orders) = try await (newFills, newOrders)
    // RN hlTradesStore.ts:41-46 keys history by the active address.
    guard !Task.isCancelled, generation == addressGeneration,
          loadedAddress?.caseInsensitiveCompare(address) == .orderedSame,
          WalletDataCache.selectedAddress?.caseInsensitiveCompare(address) == .orderedSame else { return }
    self.fills = fills
    historicalOrders = orders
  }

  func isOrderFilled(address: String, orderID: Int64) async throws -> Bool {
    struct Status: Decodable {
      struct Order: Decodable { let status: String }
      let status: String
      let order: Order?
    }
    let response: Status = try await client.request(["type": "orderStatus", "user": address, "oid": orderID])
    return response.status == "order" && response.order?.status == "filled"
  }

  func refreshPortfolio(address: String) async throws {
    let generation = addressGeneration
    let result: [PerpsPortfolioPeriod] = try await client.request(["type": "portfolio", "user": address])
    guard !Task.isCancelled, generation == addressGeneration,
          loadedAddress?.caseInsensitiveCompare(address) == .orderedSame,
          WalletDataCache.selectedAddress?.caseInsensitiveCompare(address) == .orderedSame else { return }
    portfolio = result
  }

  func prefetchCandles(symbol: String) {
    let range = PerpsChartRange(rawValue: Preference<String>.candleResolution.value) ?? .hour
    let key = "\(symbol):\(range.rawValue)"
    // RN prefetchRegistry.ts:18-20 and charts/constants.ts:6 warm 200 candles on navigation.
    candleQuery.prefetch(key) {
      let end = Int64(Date().timeIntervalSince1970 * 1000)
      let result = try await self.candles(symbol: symbol, interval: range.interval, startTime: end - range.seconds * 1000 * 200, endTime: end)
      var merged = self.candleQuery.cached(key)?.value ?? []
      let sorted = result.sorted { $0.t < $1.t }
      if let first = sorted.first {
        let overlap = merged.firstIndex { $0.t >= first.t } ?? merged.endIndex
        merged.replaceSubrange(overlap..., with: sorted)
        if merged.count > 5000 { merged.removeFirst(merged.count - 5000) }
      }
      return merged
    }
  }

  func candles(symbol: String, interval: String, startTime: Int64, endTime: Int64) async throws -> [PerpsCandle] {
    try await client.request(["type": "candleSnapshot", "req": [
      "coin": symbol, "interval": interval, "startTime": startTime, "endTime": endTime
    ]])
  }
}
