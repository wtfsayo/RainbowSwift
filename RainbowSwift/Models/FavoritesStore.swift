import Foundation
import Observation

@MainActor @Observable final class FavoritesStore {
  static let shared = FavoritesStore()
  private static let key = "favoritedTokens"
  private static let legacyKey = "discoverFavorites"
  private static let defaults = [
    "0x6b175474e89094c44da98b954eedeac495271d0f",
    "eth",
    "0x23b608675a2b2fb1890d3abbd85c5775c51691d5",
    "0x2260fac5e5542a773aa44fbcfedf7c193bc2c599"
  ]
  private static let weth = "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2"

  private(set) var tokens: [String: DiscoverToken]
  private var needsDefaults: Bool
  private var loadingDefaults = false

  private var changedDuringLoad: Set<String> = []
  private init() {
    let defaults = UserDefaults.standard
    if let data = defaults.data(forKey: Self.key),
       let saved = try? JSONDecoder().decode([String: DiscoverToken].self, from: data) {
      tokens = saved
      needsDefaults = AppEnvironment.isTest && saved["1:\(Self.weth)"] == nil
    } else if let data = defaults.data(forKey: Self.legacyKey),
              let saved = try? JSONDecoder().decode([DiscoverToken].self, from: data) {
      tokens = Dictionary(saved.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
      needsDefaults = false
      if let migrated = try? JSONEncoder().encode(tokens) {
        defaults.set(migrated, forKey: Self.key)
        defaults.removeObject(forKey: Self.legacyKey)
      }
    } else {
      tokens = [:]
      needsDefaults = true
    }
  }

  func contains(_ token: DiscoverToken) -> Bool { tokens[token.id] != nil }

  func toggle(_ token: DiscoverToken) {
    if tokens[token.id] != nil { tokens.removeValue(forKey: token.id) }
    else { tokens[token.id] = token }
    if loadingDefaults { changedDuringLoad.insert(token.id) }
    persist()
  }

  func loadDefaults() async {
    guard needsDefaults, !loadingDefaults else { return }
    loadingDefaults = true
    changedDuringLoad.removeAll()
    defer { loadingDefaults = false }
    let addresses = Self.defaults + (AppEnvironment.isTest ? [Self.weth] : [])
    var fetched: [String: DiscoverToken] = [:]
    for address in addresses {
      let search = address == "eth" ? Self.weth : address
      var components = URLComponents(string: Env.tokenSearchURL + "/v3/tokens/")
      components?.queryItems = [URLQueryItem(name: "query", value: search)]
      guard let url = components?.url else { continue }
      var request = URLRequest(url: url)
      request.setValue("application/json", forHTTPHeaderField: "Accept")
      struct Response: Decodable { let data: [DiscoverToken] }
      guard let response: Response = try? await decodeSuccessfulResponse(request),
            let token = response.data.first(where: { $0.chainId == 1 && $0.address.lowercased() == search }) else { continue }
      let result = address == "eth" ? token.asNativeEthereum() : token
      fetched[result.id] = result
    }
    guard !fetched.isEmpty else { return }
    // Preserve user changes made while metadata was loading.
    for (id, token) in fetched where tokens[id] == nil && !changedDuringLoad.contains(id) { tokens[id] = token }
    if fetched.count == addresses.count { needsDefaults = false }
    persist()
  }

  private func persist() {
    if let data = try? JSONEncoder().encode(tokens) { UserDefaults.standard.set(data, forKey: Self.key) }
  }
}
