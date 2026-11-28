import Foundation
import WalletCore

/// Token metadata and per-chain addresses from the external-token graph.
struct TokenNetworkCatalogue: Sendable {
  struct Network: Sendable {
    let address: String
    let decimals: Int
  }

  let symbol: String?
  let networks: [Int: Network]

  func address(forChain chainID: Int?) -> String? {
    guard let chainID else { return nil }
    return networks[chainID]?.address
  }

  var availableChainIDs: [Int] { networks.keys.sorted() }

  private actor Cache {
    static let shared = Cache()
    private var values: [String: (tokens: TokenNetworkCatalogue, date: Date)] = [:]

    func current(key: String) -> TokenNetworkCatalogue? {
      guard let value = values[key], Date().timeIntervalSince(value.date) < 300 else { return nil }
      return value.tokens
    }

    func store(_ tokens: TokenNetworkCatalogue, key: String) { values[key] = (tokens, Date()) }
  }

  static func fetch(address: String, chainID: Int) async throws -> TokenNetworkCatalogue? {
    let key = "\(chainID):\(address.lowercased())"
    if let cached = await Cache.shared.current(key: key) { return cached }
    let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { iconUrl networks symbol } }"
    let token: [String: Any]
    do {
      token = try await ExternalTokenCache.fetch(address: address, chainID: chainID, currency: "USD", query: query)
    } catch {
      guard let cached = ExternalTokenCache.cached(address: address, chainID: chainID, currency: "USD", query: query) else { throw error }
      token = cached
    }
    var networks: [Int: Network] = [:]
    for (key, value) in (token["networks"] as? [String: Any]) ?? [:] {
      guard let chainID = Int(key), let info = value as? [String: Any],
            let address = info["address"] as? String, !address.isEmpty,
            let decimals = (info["decimals"] as? NSNumber)?.intValue,
            let parsed = AnyAddress(string: address, coin: .ethereum) else { continue }
      networks[chainID] = Network(address: parsed.description, decimals: decimals)
    }
    let tokens = TokenNetworkCatalogue(symbol: token["symbol"] as? String, networks: networks)
    await Cache.shared.store(tokens, key: key)
    return tokens
  }
}
