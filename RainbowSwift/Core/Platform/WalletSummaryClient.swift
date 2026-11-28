import Foundation

// useWalletSummaryStore.ts:15-27,66-110 and backendNetworksStore.ts:158-160,306-307.
struct WalletSummaryClient {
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

  func balance(address: String, addresses: [String], currency: String) async throws -> Decimal? {
    guard let url = URL(string: Env.addysBaseURL + "/summary") else { throw URLError(.badURL) }
    var request = URLRequest(url: url, timeoutInterval: 30)
    request.httpMethod = "POST"
    request.setValue("Bearer \(Env.addysAPIKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let encoder = JSONEncoder()
    let currencyJSON = String(decoding: try encoder.encode(currency), as: UTF8.self)
    let addressesJSON = String(decoding: try encoder.encode(addresses), as: UTF8.self)
    request.httpBody = Data("{\"currency\":\(currencyJSON),\"addresses\":\(addressesJSON),\"enableThirdParty\":true}".utf8)
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw URLError(.badServerResponse)
    }
    guard let summary = try JSONDecoder().decode(Response.self, from: data).data.addresses[address.lowercased()]?.summary else {
      return nil
    }
    return (summary.asset_value ?? 0) + (summary.positions_value ?? 0) + (summary.claimables_value ?? 0)
  }
}
