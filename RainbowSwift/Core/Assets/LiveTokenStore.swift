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

  private struct Response: Decodable { let result: [String: Quote]? }
  private(set) var quote: Quote?
  private(set) var quotes: [String: Quote] = [:]
  private var tokenID: String?
  // RN liveTokensStore.ts:21,68-70 polls at the default five-second stale time.
  static let refreshInterval: Duration = .seconds(5)
  private var batchKey: String?

  func poll(assets: () -> [WalletAsset], currency: () -> String) async {
    while !Task.isCancelled {
      do { try await refresh(assets: assets(), currency: currency()) }
      catch { }
      // RN liveTokensStore.ts:21,68-70 uses a five-second default stale time.
      do { try await Task.sleep(for: Self.refreshInterval) }
      catch { return }
    }
  }

  func refresh(assets: [WalletAsset], currency: String) async throws {
    let ids = Array(Set(assets.map { "\($0.address):\($0.chainId)".lowercased() })).sorted()
    let requestKey = ids.joined(separator: ",") + "|\(currency)"
    if batchKey != requestKey {
      batchKey = requestKey
      quotes = [:]
    }
    guard !ids.isEmpty else { return }
    let response: Response = try await PlatformClient().get("/prices/GetCurrentPrices", query: [
      URLQueryItem(name: "tokenIds", value: ids.joined(separator: ",")),
      URLQueryItem(name: "currency", value: currency)
    ])
    guard !Task.isCancelled, batchKey == requestKey else { return }
    if let result = response.result {
      for (id, quote) in result { quotes[id.lowercased()] = quote }
    }
  }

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
