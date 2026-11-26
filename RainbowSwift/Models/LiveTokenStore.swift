import Foundation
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
    let price: String
    let midPrice: String?
    let change: Change
    let marketData: MarketData?

    var value: Double? { Double(midPrice ?? price) }
    var hourChange: Double? { Double(change.change1hPct) }
    var dayChange: Double? { Double(change.change24hPct) }
  }

  private struct Response: Decodable { let result: [String: Quote]? }
  private(set) var quote: Quote?
  private var tokenID: String?
  static let refreshInterval: Duration = .seconds(5)

  func refresh(address: String, chainId: Int, currency: String = NativeCurrency.selected.code) async throws {
    let requestedID = "\(address):\(chainId)".lowercased()
    let requestKey = "\(requestedID):\(currency)"
    if tokenID != requestKey {
      tokenID = requestKey
      quote = nil
    }
    let response: Response = try await PlatformClient().get("/prices/GetCurrentPrices", query: [
      URLQueryItem(name: "tokenIds", value: requestedID),
      URLQueryItem(name: "currency", value: currency)
    ])
    guard !Task.isCancelled, tokenID == requestKey else { return }
    if let value = response.result?.first(where: { $0.key.lowercased() == requestedID })?.value {
      quote = value
    }
  }
}
