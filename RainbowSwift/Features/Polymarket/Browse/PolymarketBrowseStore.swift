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
  var id: String { tokenId }

  enum CodingKeys: String, CodingKey {
    case tokenId = "token_id", eventId = "event_id", slug, icon, outcome
    case currentSize = "current_size", currentValue = "current_value"
    case unrealizedPnl = "unrealized_pnl", redeemable
  }
}

@MainActor @Observable final class PolymarketBrowseStore {
  private(set) var events: [PolymarketEvent] = []
  private(set) var searchEvents: [PolymarketEvent] = []
  private(set) var positions: [PolymarketPosition] = []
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
    positions = address.flatMap { WalletDataCache.load([PolymarketPosition].self, name: "polymarket-positions", address: $0, version: 3) } ?? []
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
      guard request == positionRequest else { return }
      positions = page.data
      WalletDataCache.save(page.data, name: "polymarket-positions", address: address, version: 3)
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
