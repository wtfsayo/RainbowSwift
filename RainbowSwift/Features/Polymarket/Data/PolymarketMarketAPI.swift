// Port of src/features/polymarket/screens/polymarket-market-sheet/PolymarketMarketSheet.tsx
import Foundation
struct PolymarketMarketMetadata: Decodable {
  let id: String
  let clobTokenIds: String?
  let positionIds: [String]?
  let version: String?
  let outcomes: String?
  let sportsMarketType: String?
  let icon: String?
  var tokenIDs: [String] {
    let ids: [String]
    if version == "v2" {
      ids = positionIds ?? []
    } else if version == "v1", let data = clobTokenIds?.data(using: .utf8) {
      ids = (try? JSONDecoder().decode([String].self, from: data)) ?? []
    } else {
      return []
    }
    guard let outcomes, let data = outcomes.data(using: .utf8),
          let labels = try? JSONDecoder().decode([String].self, from: data),
          ids.count == labels.count, ids.allSatisfy({ !$0.isEmpty && $0.allSatisfy({ $0.isASCII && $0.isNumber }) }) else { return [] }
    return ids
  }
}

private struct MarketMetadataEvent: Decodable { let markets: [PolymarketMarketMetadata]? }
struct PolymarketPricePoint: Decodable { let t: Double; let p: Double }
private struct PriceHistory: Decodable { let history: [PolymarketPricePoint] }
struct PolymarketOrderBook: Decodable {
  struct Level: Decodable { let price: String; let size: String }
  let bids: [Level]
  let asks: [Level]
  let tick_size: String?
}

enum PolymarketMarketAPI {
  static func metadata(eventID: String) async throws -> [PolymarketMarketMetadata] {
    var components = URLComponents(string: "https://gamma-api.polymarket.com")!
    components.queryItems = [URLQueryItem(name: "version", value: "v1"), URLQueryItem(name: "version", value: "v2")]
    components.path = "/events/" + eventID
    guard let url = components.url else { throw URLError(.badURL) }
    return try await fetch(MarketMetadataEvent.self, url: url).markets ?? []
  }
  static func history(tokenID: String, interval: String, fidelity: Int) async throws -> [PolymarketPricePoint] {
    var components = URLComponents(string: "https://clob.polymarket.com/prices-history")!
    components.queryItems = [URLQueryItem(name: "market", value: tokenID), URLQueryItem(name: "interval", value: interval), URLQueryItem(name: "fidelity", value: String(fidelity))]
    guard let url = components.url else { throw URLError(.badURL) }
    return try await fetch(PriceHistory.self, url: url).history
  }
  static func book(tokenID: String) async throws -> PolymarketOrderBook {
    guard var components = URLComponents(string: Env.platformBaseURL + "/v1/polymarket/clob/book") else { throw URLError(.badURL) }
    components.queryItems = [URLQueryItem(name: "token_id", value: tokenID)]
    guard let url = components.url else { throw URLError(.badURL) }
    return try await fetch(PolymarketOrderBook.self, url: url)
  }
  private static func fetch<T: Decodable>(_ type: T.Type, url: URL) async throws -> T {
    let (data, response) = try await URLSession.shared.data(from: url)
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(type, from: data)
  }
}
