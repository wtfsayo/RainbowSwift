// Port of src/features/polymarket/stores/polymarketEventsStore.ts
// Browse data: Gamma events (26/page, active, not archived or closed, volume24hr descending)
//   search: Gamma public-search (10/page, active, 500ms debounce in view)
//   portfolio: Data API v2 positions for selected address, filter_amount=1
import Foundation
import Observation

@MainActor enum PolymarketRefresh {
  static func positionsAndBalance(proxy: String, wallet: PolymarketStore, positions: PolymarketBrowseStore) async {
    async let refreshedPositions: Void = positions.loadPositions(address: proxy)
    async let balance: Void = wallet.refreshWithdrawalBalance(proxyAddress: proxy)
    _ = await (refreshedPositions, balance)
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

  }

  init() {
    restoreEvents(category: category)
    if let owner = WalletDataCache.selectedAddress,
       let proxy = PolymarketWalletCache.load(owner: owner) {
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
      WalletDataCache.save(CachedEvents(events: events), name: "polymarket-events", address: category, version: 3)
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
