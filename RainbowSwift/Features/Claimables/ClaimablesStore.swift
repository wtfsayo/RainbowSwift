// Port of src/resources/addys/claimables/query.ts
import Foundation
import Observation

// src/resources/addys/claimables/types.ts and query.ts
struct ClaimablesResponse: Decodable {
  struct Metadata: Decodable {
    let status: String
  }
  struct Payload: Decodable {
    let claimables: [AddysClaimable]
  }
  let metadata: Metadata
  let payload: Payload
}

enum ClaimableEligibility {
  static func supports(actionType: String?, hasActions: Bool) -> Bool {
    guard hasActions, let actionType else { return false }
    return actionType == "transaction" || actionType == "multi_transaction" || actionType == "sponsored"
  }
}

struct AddysClaimable: Codable, Identifiable {
  struct Colors: Codable {
    let primary: String?
    let fallback: String?
    let shadow: String?
  }
  struct Dapp: Codable {
    let name: String
    let url: String
    let iconURL: String
    let colors: Colors
    enum CodingKeys: String, CodingKey { case name, url, iconURL = "icon_url", colors }
  }
  struct Asset: Codable {
    struct Network: Codable {
      let address: String
      let decimals: Int?
    }
    let assetCode: String
    let decimals: Int
    let iconURL: String?
    let name: String
    let symbol: String
    let colors: Colors?
    let network: String?
    let chainID: Int?
    let networks: [String: Network]?
    let type: String?
    enum CodingKeys: String, CodingKey {
      case assetCode = "asset_code", decimals, iconURL = "icon_url", name, symbol, colors, network, networks, type
      case chainID = "chain_id"
    }
  }
  struct AssetAmount: Codable {
    let asset: Asset
    let amount: String
    let usdValue: Decimal
    enum CodingKeys: String, CodingKey { case asset, amount, usdValue = "usd_value" }
  }
  struct Action: Codable {
    let addressTo: String?
    let calldata: String?
    let chainID: Int?
    let url: String?
    let method: String?
    enum CodingKeys: String, CodingKey {
      case addressTo = "address_to", calldata, chainID = "chain_id", url, method
    }
  }

  var id: String { uniqueID }
  let name: String
  let uniqueID: String
  let type: String
  let network: Int
  let dapp: Dapp
  let asset: Asset?
  let assets: [AssetAmount]
  let actionType: String?
  let actions: [Action]?
  let creatorAddress: String?
  var totalValue: Decimal { assets.reduce(0) { $0 + $1.usdValue } }

  enum CodingKeys: String, CodingKey {
    case name, uniqueID = "unique_id", type, network, dapp, asset, assets
    case actionType = "claim_action_type", actions = "claim_action", creatorAddress = "creator_address"
  }
}

@MainActor @Observable
final class ClaimablesStore {
  private(set) var claimables: [AddysClaimable]?
  private(set) var error: Error?
  private(set) var isLoading = false
  private var generation = 0
  private let session: URLSession
  private let baseURL: String
  private let apiKey: String
  private var cacheKey: String?

  init(baseURL: String = Env.addysBaseURL, apiKey: String = Env.addysAPIKey, session: URLSession = .shared) {
    self.baseURL = baseURL
    self.apiKey = apiKey
    self.session = session
    if let address = WalletDataCache.selectedAddress { restore(address: address, currency: NativeCurrency.selected.code) }
  }

  func load(address: String, currency: String, chainIds: [Int]) async {
    let key = address.lowercased() + "|" + currency.lowercased()
    if cacheKey != key { restore(address: address, currency: currency) }
    generation += 1
    let requestGeneration = generation
    error = nil
    isLoading = claimables == nil
    do {
      guard !apiKey.isEmpty, let base = URL(string: baseURL) else { throw URLError(.badURL) }
      let path = chainIds.map(String.init).joined(separator: ",")
      let endpoint = base.appendingPathComponent(path).appendingPathComponent(address).appendingPathComponent("claimables")
      guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else { throw URLError(.badURL) }
      components.queryItems = [URLQueryItem(name: "currency", value: currency.lowercased())]
      guard let url = components.url else { throw URLError(.badURL) }
      var request = URLRequest(url: url, timeoutInterval: 20)
      request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
      let (data, response) = try await session.data(for: request)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
      let result = try JSONDecoder().decode(ClaimablesResponse.self, from: data)
      let values = result.payload.claimables.filter {
        ClaimableEligibility.supports(actionType: $0.actionType, hasActions: !($0.actions?.isEmpty ?? true))
      }.sorted { $0.totalValue > $1.totalValue }
      guard generation == requestGeneration else { return }
      claimables = values
      WalletDataCache.save(values, name: "claimables", address: address, currency: currency, version: 2)
      isLoading = false
    } catch {
      guard generation == requestGeneration else { return }
      self.error = error
      isLoading = false
    }
  }

  func markClaimed(_ id: String, address: String, currency: String) {
    guard let values = claimables else { return }
    let remaining = values.filter { $0.uniqueID != id }
    claimables = remaining
    WalletDataCache.save(remaining, name: "claimables", address: address, currency: currency, version: 2)
  }

  func restore(address: String, currency: String) {
    guard cacheKey != address.lowercased() + "|" + currency.lowercased() else { return }
    generation += 1
    isLoading = false
    cacheKey = address.lowercased() + "|" + currency.lowercased()
    claimables = WalletDataCache.load([AddysClaimable].self, name: "claimables", address: address, currency: currency, version: 2)
  }
}
