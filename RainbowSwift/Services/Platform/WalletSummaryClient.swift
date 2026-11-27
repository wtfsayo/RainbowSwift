import Foundation

// useWalletSummaryStore.ts:15-27,66-110 and backendNetworksStore.ts:158-160,306-307.
struct WalletSummaryClient {
  private struct CachedBalance: Codable {
    let addresses: [String]
    let balance: Decimal
  }

  static func cachedBalance(address: String, addresses: [String], currency: String) -> Decimal? {
    let cached = WalletDataCache.load(CachedBalance.self, name: "summary", address: address, currency: currency, version: 1)
    return cached?.addresses == addresses.map({ $0.lowercased() }) ? cached?.balance : nil
  }

  static func saveBalance(_ balance: Decimal, address: String, addresses: [String], currency: String) {
    WalletDataCache.save(CachedBalance(addresses: addresses.map { $0.lowercased() }, balance: balance), name: "summary", address: address, currency: currency, version: 1)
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

  private struct NetworkResponse: Decodable {
    struct Data: Decodable {
      struct Network: Decodable {
        struct Services: Decodable {
          struct Addys: Decodable { let positions: Bool }
          let addys: Addys
        }
        let id: LossyInt
        let enabledServices: Services
      }
      let networks: [Network]
    }
    let data: Data
  }

  func supportedChains() async throws -> (all: [Int], positions: [Int]) {
    guard let url = URL(string: Env.metadataBaseURL + "/v1/graph") else { throw URLError(.badURL) }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject: [
      "query": "query getNetworks($device: Device!, $includeTestnets: Boolean!) { networks(device: $device, includeTestnets: $includeTestnets) { id enabledServices { addys { positions } } } }",
      "variables": ["device": "APP", "includeTestnets": true]
    ])
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      throw URLError(.badServerResponse)
    }
    let networks = try JSONDecoder().decode(NetworkResponse.self, from: data).data.networks
    let localChains = AppEnvironment.isTest ? [1337, 1338] : []
    return (networks.map(\.id.value) + localChains,
            networks.filter(\.enabledServices.addys.positions).map(\.id.value))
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
