import Foundation

// useWalletSummaryStore.ts:15-27,66-110 and backendNetworksStore.ts:158-160,306-307.
struct WalletSummaryClient {
  private struct SummaryKey: Hashable {
    let addresses: [String]
    let currency: String
  }

  // useWalletSummaryStore.ts:55-63 keeps previous data and persists it despite cacheTime: 0.
  @MainActor private static let cache = QueryCache<SummaryKey, [String: Decimal]>(staleTime: 120, cacheTime: .infinity)

  private struct CachedBalance: Codable {
    let addresses: [String]
    let balance: Decimal
  }

  static func cachedBalance(address: String, addresses: [String], currency: String) -> Decimal? {
    let cached = WalletDataCache.load(CachedBalance.self, name: WalletDataCache.summaryName, address: address, currency: currency, version: WalletDataCache.summaryVersion)
    return cached?.addresses == addresses.map({ $0.lowercased() }) ? cached?.balance : nil
  }

  static func saveBalance(_ balance: Decimal, address: String, addresses: [String], currency: String) {
    WalletDataCache.save(CachedBalance(addresses: addresses.map { $0.lowercased() }, balance: balance), name: WalletDataCache.summaryName, address: address, currency: currency, version: WalletDataCache.summaryVersion)
  }
  private struct Response: Decodable {
    struct Data: Decodable {
      struct Entry: Decodable {
        struct Summary: Decodable {
          let asset_value: Decimal?
          let positions_value: Decimal?
          let claimables_value: Decimal?
        }
        let summary: Summary
      }
      let addresses: [String: Entry]
    }
    let data: Data
  }


  func supportedChains() async throws -> (all: [Int], positions: [Int]) {
    let networks = try await BackendNetworksClient().fetchNetworks()
    return (networks.map(\.id), networks.filter { $0.enabledServices?.addys?.positions == true }.map(\.id))
  }

  @MainActor
  func balance(address: String, addresses: [String], currency: String) async throws -> Decimal? {
    try await balances(addresses: addresses, currency: currency)[address.lowercased()]
  }

  @MainActor
  func cachedBalances(addresses: [String], currency: String) -> [String: Decimal] {
    let key = SummaryKey(addresses: addresses.sorted(), currency: currency)
    if let cached = Self.cache.cached(key) { return cached.value }
    var balances: [String: Decimal] = [:]
    for address in addresses {
      if let balance = Self.cachedBalance(address: address, addresses: addresses, currency: currency) {
        balances[address.lowercased()] = balance
      }
    }
    return balances
  }

  @MainActor
  func balances(addresses: [String], currency: String) async throws -> [String: Decimal] {
    let key = SummaryKey(addresses: addresses.sorted(), currency: currency)
    // useWalletSummaryStore.ts:58 retries 10 times with createQueryStore backoff (QueryRetry).
    return try await Self.cache.fetch(key) { try await QueryRetry.run(retries: 10) {
      guard let url = URL(string: Env.addysBaseURL + "/summary") else { throw URLError(.badURL) }
      var request = URLRequest(url: url, timeoutInterval: 30)
      request.httpMethod = "POST"
      request.setValue("Bearer \(Env.addysAPIKey)", forHTTPHeaderField: "Authorization")
      request.setValue("application/json", forHTTPHeaderField: "Accept")
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: [
        "currency": currency, "addresses": addresses, "enableThirdParty": true
      ])
      let (data, response) = try await URLSession.shared.data(for: request)
      guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
      guard (200..<300).contains(http.statusCode) else {
        throw NSError(domain: "WalletSummaryHTTP", code: http.statusCode)
      }
      let entries = try JSONDecoder().decode(Response.self, from: data).data.addresses
      var balances: [String: Decimal] = [:]
      for (address, entry) in entries {
        balances[address.lowercased()] = (entry.summary.asset_value ?? 0) + (entry.summary.positions_value ?? 0) + (entry.summary.claimables_value ?? 0)
      }
      for address in addresses {
        if let balance = balances[address.lowercased()] {
          Self.saveBalance(balance, address: address, addresses: addresses, currency: currency)
        }
      }
      return balances
    } }
  }
}
