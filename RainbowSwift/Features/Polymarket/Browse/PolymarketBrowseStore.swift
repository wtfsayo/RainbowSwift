// Port of src/features/polymarket/stores/polymarketEventsStore.ts
// Browse data: Gamma events (26/page, active, not archived or closed, volume24hr descending)
//   search: Gamma public-search (10/page, active, 500ms debounce in view)
//   portfolio: Data API v2 positions for selected address, filter_amount=1
import Foundation
import Observation

struct PolymarketPosition: Codable, Identifiable {
  let tokenId: String
  let eventId: String
  let slug: String
  let icon: String?
  let outcome: String
  let currentSize: Double
  let currentValue: Double
  let unrealizedPnl: Double
  let redeemable: Bool
  let proxyWallet: String?
  let conditionId: String?
  let entryCostUSDC: Double?
  let currentPrice: Double?
  let eventSlug: String?
  let outcomeIndex: Int?
  let negativeRisk: Bool?
  var market: PolymarketMarket?
  var event: PolymarketEvent?
  var teams: [PolymarketTeam]? = nil
  var id: String { tokenId }

  enum CodingKeys: String, CodingKey {
    case tokenId = "token_id", eventId = "event_id", slug, icon, outcome
    case currentSize = "current_size", currentValue = "current_value"
    case unrealizedPnl = "unrealized_pnl", redeemable
    case proxyWallet = "proxy_wallet", conditionId = "condition_id", entryCostUSDC = "entry_cost_usdc"
    case currentPrice = "current_price", eventSlug = "event_slug", outcomeIndex = "outcome_index", negativeRisk = "negative_risk"
    case market, event
  }
}

@MainActor @Observable final class PolymarketPositionUpdates {
  static let shared = PolymarketPositionUpdates()

  private struct Redemption {
    let position: PolymarketPosition
    let credit: Decimal
    var settled = false
    var positionPending = true
    var balancePending = true
  }

  private var redemptions: [UUID: Redemption] = [:]
  private var latest: [String: [String: PolymarketPosition]] = [:]
  private struct BuyChange {
    let market: PolymarketMarket
    let event: PolymarketEvent
    let outcomeIndex: Int
    let teams: [PolymarketTeam]?
    var amounts: PolymarketOrderAmounts
  }
  private enum Change {
    case reservation
    case buy(BuyChange)
    case removal(settled: Bool)
  }
  private struct Operation {
    let id: UUID
    var change: Change
  }
  private struct PendingPositions {
    let baseline: PolymarketPosition?
    var operations: [Operation]
    var updatedAt: Date
  }
  private var pendingPositions: [String: [String: PendingPositions]] = [:]

  func beginBuy(proxy: String, tokenID: String) -> UUID {
    let address = key(proxy)
    let id = UUID()
    guard let cached = latest[address] else { return id }
    var pending = pendingPositions[address]?[tokenID] ?? PendingPositions(baseline: cached[tokenID], operations: [], updatedAt: Date())
    pending.operations.append(Operation(id: id, change: .reservation))
    pending.updatedAt = Date()
    pendingPositions[address, default: [:]][tokenID] = pending
    return id
  }

  func publishBuy(proxy: String, tokenID: String, id: UUID, market: PolymarketMarket, event: PolymarketEvent,
                  outcomeIndex: Int, teams: [PolymarketTeam]?, amounts: PolymarketOrderAmounts) {
    let address = key(proxy)
    guard var pending = pendingPositions[address]?[tokenID],
          let index = pending.operations.firstIndex(where: { $0.id == id }),
          case .reservation = pending.operations[index].change else { return }
    pending.operations.remove(at: index)
    pending.operations.append(Operation(id: id, change: .buy(BuyChange(market: market, event: event, outcomeIndex: outcomeIndex, teams: teams, amounts: amounts))))
    pending.updatedAt = Date()
    pendingPositions[address]?[tokenID] = pending
    latest[address]?[tokenID] = expectedPosition(pending, proxy: proxy, tokenID: tokenID)
  }

  func finishBuy(proxy: String, tokenID: String, id: UUID, amounts: PolymarketOrderAmounts?, discard: Bool) {
    let address = key(proxy)
    guard var pending = pendingPositions[address]?[tokenID],
          let index = pending.operations.firstIndex(where: { $0.id == id }) else { return }
    if discard {
      pending.operations.remove(at: index)
    } else if let amounts, case .buy(var buy) = pending.operations[index].change {
      buy.amounts = amounts
      pending.operations[index].change = .buy(buy)
    }
    updatePending(pending, address: address, tokenID: tokenID)
  }

  private func updatePending(_ pending: PendingPositions, address: String, tokenID: String) {
    var pending = pending
    pending.updatedAt = Date()
    latest[address, default: [:]][tokenID] = expectedPosition(pending, proxy: address, tokenID: tokenID)
    if pending.operations.isEmpty {
      pendingPositions[address]?.removeValue(forKey: tokenID)
    } else {
      pendingPositions[address, default: [:]][tokenID] = pending
    }
  }

  private func expectedPosition(_ pending: PendingPositions, proxy: String, tokenID: String) -> PolymarketPosition? {
    pending.operations.reduce(pending.baseline) { current, operation in
      switch operation.change {
      case .reservation: return current
      case .removal: return nil
      case .buy(let change):
        let index = change.outcomeIndex
        guard index >= 0, index < change.market.outcomeNames.count else { return current }
        let size = (current?.currentSize ?? 0) + NSDecimalNumber(decimal: change.amounts.tokens).doubleValue
        let cost = (current?.entryCostUSDC ?? 0) + NSDecimalNumber(decimal: change.amounts.usd).doubleValue
        let price = index < change.market.prices.count ? Double(change.market.prices[index]) ?? (size == 0 ? 0 : cost / size) : (size == 0 ? 0 : cost / size)
        let value = size * price
        return PolymarketPosition(tokenId: tokenID, eventId: change.event.id, slug: change.market.slug ?? "",
          icon: change.market.icon, outcome: change.market.outcomeNames[index], currentSize: size, currentValue: value,
          unrealizedPnl: value - cost, redeemable: false, proxyWallet: proxy, conditionId: change.market.conditionId,
          entryCostUSDC: cost, currentPrice: price, eventSlug: change.event.slug, outcomeIndex: index,
          negativeRisk: change.market.negRisk, market: change.market, event: change.event, teams: current?.teams ?? change.teams)
      }
    }
  }

  func mergeBuys(_ positions: [PolymarketPosition], proxy: String) -> [PolymarketPosition] {
    var result = Dictionary(positions.map { ($0.tokenId, $0) }, uniquingKeysWith: { _, last in last })
    for (token, pending) in pendingPositions[key(proxy)] ?? [:] {
      result[token] = expectedPosition(pending, proxy: proxy, tokenID: token)
    }
    return Array(result.values)
  }

  private func key(_ address: String) -> String { address.lowercased() }

  func position(tokenID: String, proxy: String) -> PolymarketPosition? {
    latest[key(proxy)]?[tokenID]
  }

  func positions(proxy: String) -> [PolymarketPosition]? {
    latest[key(proxy)].map { Array($0.values) }
  }
  func beginRedemption(position: PolymarketPosition) -> UUID {
    let claim = position.currentSize == position.currentValue
    return beginRemoval(position: position, credit: claim ? Decimal(position.currentValue) : 0)
  }

  func finishRedemption(_ id: UUID, succeeded: Bool) {
    guard let update = redemptions[id] else { return }
    if succeeded {
      redemptions[id]?.settled = true
      if let proxy = update.position.proxyWallet {
        let address = key(proxy)
        let token = update.position.tokenId
        if var pending = pendingPositions[address]?[token],
           let index = pending.operations.firstIndex(where: { $0.id == id }) {
          pending.operations[index].change = .removal(settled: true)
          updatePending(pending, address: address, tokenID: token)
        }
      }
    } else {
      redemptions.removeValue(forKey: id)
      if let proxy = update.position.proxyWallet {
        let address = key(proxy)
        let token = update.position.tokenId
        if var pending = pendingPositions[address]?[token] {
          pending.operations.removeAll { $0.id == id }
          updatePending(pending, address: address, tokenID: token)
        }
      }
    }
  }

  func beginSale(position: PolymarketPosition, credit: Decimal) -> UUID {
    beginRemoval(position: position, credit: credit)
  }

  private func beginRemoval(position: PolymarketPosition, credit: Decimal) -> UUID {
    let id = UUID()
    redemptions[id] = Redemption(position: position, credit: credit)
    if let proxy = position.proxyWallet {
      let address = key(proxy)
      let token = position.tokenId
      var pending = pendingPositions[address]?[token] ?? PendingPositions(baseline: latest[address]?[token] ?? position, operations: [], updatedAt: Date())
      pending.operations.append(Operation(id: id, change: .removal(settled: false)))
      updatePending(pending, address: address, tokenID: token)
    }
    return id
  }

  func finishSale(_ id: UUID, succeeded: Bool) {
    finishRedemption(id, succeeded: succeeded)
  }


  func balanceCredit(proxy: String) -> Decimal {
    redemptions.values.reduce(0) { total, update in
      total + (update.balancePending && update.position.proxyWallet?.caseInsensitiveCompare(proxy) == .orderedSame ? update.credit : 0)
    }
  }

  func publish(_ positions: [PolymarketPosition], proxy: String) {
    let address = key(proxy)
    let indexed = Dictionary(positions.map { ($0.tokenId, $0) }, uniquingKeysWith: { _, last in last })
    for (token, pending) in pendingPositions[address] ?? [:] {
      let expected = expectedPosition(pending, proxy: proxy, tokenID: token)
      let ready = pending.operations.allSatisfy { operation in
        switch operation.change {
        case .reservation: return false
        case .buy: return true
        case .removal(let settled): return settled
        }
      }
      let caughtUp: Bool
      if let expected {
        let hasRemoval = pending.operations.contains { operation in
          if case .removal = operation.change { return true }
          return false
        }
        caughtUp = !hasRemoval && (indexed[token].map { $0.currentSize >= expected.currentSize } ?? false)
      } else {
        caughtUp = indexed[token] == nil
      }
      if Date().timeIntervalSince(pending.updatedAt) >= 120 || (ready && caughtUp) {
        pendingPositions[address]?.removeValue(forKey: token)
      }
    }
    latest[address] = Dictionary(mergeBuys(positions, proxy: proxy).map { ($0.tokenId, $0) }, uniquingKeysWith: { _, last in last })
    for id in redemptions.keys {
      guard var update = redemptions[id], update.settled,
            update.position.proxyWallet?.caseInsensitiveCompare(proxy) == .orderedSame,
            indexed[update.position.tokenId] == nil else { continue }
      update.positionPending = false
      if update.balancePending { redemptions[id] = update } else { redemptions.removeValue(forKey: id) }
    }
  }

  func settledBalanceOperations(proxy: String) -> Set<UUID> {
    Set(redemptions.compactMap { id, update in
      update.settled && update.position.proxyWallet?.caseInsensitiveCompare(proxy) == .orderedSame ? id : nil
    })
  }

  func reconcileBalance(proxy: String, operations: Set<UUID>) {
    for id in operations {
      guard var update = redemptions[id], update.settled,
            update.position.proxyWallet?.caseInsensitiveCompare(proxy) == .orderedSame else { continue }
      update.balancePending = false
      if update.positionPending { redemptions[id] = update } else { redemptions.removeValue(forKey: id) }
    }
  }
}

@MainActor @Observable final class PolymarketBrowseStore {
  static let sharedPositions = PolymarketBrowseStore()
  let positionPrices = PolymarketLivePrices()
  private(set) var events: [PolymarketEvent] = []
  private(set) var searchEvents: [PolymarketEvent] = []
  private var fetchedPositions: [PolymarketPosition] = []
  var positions: [PolymarketPosition] {
    guard let positionsAddress else { return [] }
    return PolymarketPositionUpdates.shared.positions(proxy: positionsAddress) ?? fetchedPositions
  }

  struct PositionsSummary {
    let active: [PolymarketPosition]
    let value: Decimal
    var truncatedValue: Decimal {
      var input = value
      var result = Decimal()
      NSDecimalRound(&result, &input, 2, value < 0 ? .up : .down)
      return result
    }
  }

  func positionsSummary(prices: [String: Double]) -> PositionsSummary {
    let active = positions.filter { !$0.redeemable || $0.currentValue != 0 }
    let value = active.reduce(Decimal.zero) { total, position in
      if !position.redeemable, let price = prices[position.tokenId] {
        return total + Decimal(position.currentSize) * Decimal(price)
      }
      return total + Decimal(position.currentValue)
    }
    return PositionsSummary(active: active, value: value)
  }
  private(set) var loading = false
  private(set) var searchLoading = false
  private(set) var positionsLoading = false
  private(set) var error: String?
  private(set) var searchError: String?
  private(set) var positionsError: String?
  private var category = "trending"
  private var offset = 0
  private var hasMore = true
  private var browseRequest = UUID()
  private var searchRequest = UUID()
  private var positionRequest = UUID()
  private var searchPage = 1
  private var searchHasMore = false
  private var query = ""
  private var positionsAddress: String?
  private struct CachedEvents: Codable {
    let events: [PolymarketEvent]
    let offset: Int
    let hasMore: Bool
  }

  init() {
    restoreEvents(category: category)
    if let owner = WalletDataCache.selectedAddress,
       let proxy = WalletDataCache.load(String.self, name: "polymarket-wallet", address: owner, version: 1, maxAge: 7 * 24 * 60 * 60) {
      restorePositions(address: proxy)
    }
  }

  func restorePositions(address: String?) {
    let normalized = address?.lowercased()
    guard positionsAddress != normalized else { return }
    positionRequest = UUID()
    positionsAddress = normalized
    positionsLoading = false
    let cached = address.flatMap { WalletDataCache.load([PolymarketPosition].self, name: "polymarket-positions", address: $0, version: 3) }
    fetchedPositions = cached ?? []
    if let address, let cached { PolymarketPositionUpdates.shared.publish(cached, proxy: address) }
  }
  private func restoreEvents(category: String) {
    let cached = WalletDataCache.load(CachedEvents.self, name: "polymarket-events", address: category, version: 3)
    events = cached?.events ?? []
    offset = 0
    hasMore = true
  }


  func selectCategory(_ category: String) async {
    self.category = category
    browseRequest = UUID()
    restoreEvents(category: category)
    loading = false
    await loadMore()
  }

  func loadMore() async {
    guard hasMore, !loading else { return }
    let request = browseRequest
    let requestedOffset = offset
    loading = true
    error = nil
    var params = [URLQueryItem(name: "limit", value: "26"), URLQueryItem(name: "active", value: "true"), URLQueryItem(name: "archived", value: "false"), URLQueryItem(name: "closed", value: "false"), URLQueryItem(name: "order", value: "volume24hr"), URLQueryItem(name: "ascending", value: "false")]
    if requestedOffset > 0 { params.append(URLQueryItem(name: "offset", value: String(requestedOffset))) }
    if category != "trending" { params.append(URLQueryItem(name: "tag_slug", value: category)) }
    do {
      let page: [PolymarketEvent] = try await fetch(host: "gamma-api.polymarket.com", path: "/events", params: params)
      guard request == browseRequest else { return }
      if requestedOffset == 0 { events = [] }
      let existing = Set(events.map(\.id))
      events.append(contentsOf: page.filter { $0.ended != true && !existing.contains($0.id) })
      offset += page.count
      hasMore = page.count == 26
      WalletDataCache.save(CachedEvents(events: events, offset: offset, hasMore: hasMore), name: "polymarket-events", address: category, version: 3)
      loading = false
    } catch {
      guard request == browseRequest else { return }
      self.error = error.localizedDescription
      loading = false
    }
  }

  func search(_ text: String) async {
    searchRequest = UUID()
    query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    searchEvents = []
    searchPage = 1
    searchHasMore = !query.isEmpty
    searchLoading = false
    searchError = nil
    await searchMore()
  }

  func searchMore() async {
    guard searchHasMore, !searchLoading else { return }
    let request = searchRequest
    searchLoading = true
    searchError = nil
    let params = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "search_profiles", value: "false"), URLQueryItem(name: "events_status", value: "active"), URLQueryItem(name: "limit_per_type", value: "10"), URLQueryItem(name: "page", value: String(searchPage))]
    do {
      let page: SearchResponse = try await fetch(host: "gamma-api.polymarket.com", path: "/public-search", params: params)
      guard request == searchRequest else { return }
      let existing = Set(searchEvents.map(\.id))
      searchEvents.append(contentsOf: (page.events ?? []).filter { !existing.contains($0.id) })
      searchHasMore = page.pagination?.hasMore ?? false
      searchPage += 1
      searchLoading = false
    } catch {
      guard request == searchRequest else { return }
      searchError = error.localizedDescription
      searchLoading = false
    }
  }

  func loadPositions(address: String?) async {
    restorePositions(address: address)
    positionRequest = UUID()
    let request = positionRequest
    positionsError = nil
    guard let address, !address.isEmpty else { positionsLoading = false; return }
    positionsLoading = true
    do {
      let page: PositionResponse = try await fetch(host: "data-api.polymarket.com", path: "/v2/positions", params: [URLQueryItem(name: "user", value: address), URLQueryItem(name: "filter_amount", value: "1")])
      var enriched = page.data
      if !enriched.isEmpty {
        let slugs = Set(enriched.map(\.slug))
        let params = [URLQueryItem(name: "closed", value: "any"), URLQueryItem(name: "limit", value: String(slugs.count)),
                      URLQueryItem(name: "version", value: "v1"), URLQueryItem(name: "version", value: "v2")]
          + slugs.sorted().map { URLQueryItem(name: "slug", value: $0) }
        let markets: [PositionMarket] = try await fetch(host: "gamma-api.polymarket.com", path: "/markets", params: params)
        let marketsBySlug = Dictionary(markets.compactMap { item in item.market.slug.map { ($0, item) } }, uniquingKeysWith: { first, _ in first })
        var teamsByEvent: [String: [PolymarketTeam]] = [:]
        for item in markets {
          guard let event = item.events?.first, event.hasGame, teamsByEvent[event.id] == nil else { continue }
          if let teams = await PolymarketTeamsAPI.fetchTeams(for: event) { teamsByEvent[event.id] = teams }
        }
        enriched = enriched.compactMap { position in
          guard let item = marketsBySlug[position.slug] else { return nil }
          var position = position
          position.event = item.events?.first
          position.market = item.market
          position.teams = item.events?.first.flatMap { teamsByEvent[$0.id] }
          return position
        }
      }
      guard request == positionRequest else { return }
      fetchedPositions = enriched
      PolymarketPositionUpdates.shared.publish(enriched, proxy: address)
      WalletDataCache.save(enriched, name: "polymarket-positions", address: address, version: 3)
      positionsLoading = false
    } catch {
      guard request == positionRequest else { return }
      positionsError = error.localizedDescription
      positionsLoading = false
    }
  }

  private struct SearchResponse: Decodable {
    struct Pagination: Decodable { let hasMore: Bool? }
    let events: [PolymarketEvent]?
    let pagination: Pagination?
  }
  private struct PositionResponse: Decodable { let data: [PolymarketPosition] }
  private struct PositionMarket: Decodable {
    let market: PolymarketMarket
    let events: [PolymarketEvent]?

    private enum CodingKeys: String, CodingKey { case events }

    init(from decoder: Decoder) throws {
      market = try PolymarketMarket(from: decoder)
      events = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent([PolymarketEvent].self, forKey: .events)
    }
  }

  private func fetch<T: Decodable>(host: String, path: String, params: [URLQueryItem]) async throws -> T {
    var components = URLComponents()
    components.scheme = "https"
    components.host = host
    components.path = path
    components.queryItems = params
    guard let url = components.url else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.timeoutInterval = 30
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(T.self, from: data)
  }
}
