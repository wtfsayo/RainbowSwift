import Foundation
import Observation

@MainActor @Observable final class FavoritesStore {
  static let shared = FavoritesStore()
  private static let key = "favoritedTokens"
  private static let orderKey = "favoritedTokensOrder"
  private static let legacyKey = "discoverFavorites"
  private static let defaults = [
    "0x6b175474e89094c44da98b954eedeac495271d0f",
    "eth",
    "0x23b608675a2b2fb1890d3abbd85c5775c51691d5",
    "0x2260fac5e5542a773aa44fbcfedf7c193bc2c599"
  ]
  private static let weth = "0xc02aaa39b223fe8d0a0e5c4f27ead9083c756cc2"

  private(set) var tokens: [String: DiscoverToken]
  private(set) var order: [String]
  var orderedTokens: [DiscoverToken] { order.compactMap { tokens[$0] } }
  private var needsDefaults: Bool
  private var loadingDefaults = false

  private var changedDuringLoad: Set<String> = []
  private init() {
    order = []
    let defaults = UserDefaults.standard
    if let data = defaults.data(forKey: Self.key),
       let saved = try? JSONDecoder().decode([String: DiscoverToken].self, from: data) {
      tokens = saved
      needsDefaults = AppEnvironment.isTest && saved["1:\(Self.weth)"] == nil
    } else if let data = defaults.data(forKey: Self.legacyKey),
              let saved = try? JSONDecoder().decode([DiscoverToken].self, from: data) {
      tokens = Dictionary(saved.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
      order = saved.map(\.id)
      needsDefaults = false
      if let migrated = try? JSONEncoder().encode(tokens) {
        defaults.set(migrated, forKey: Self.key)
        defaults.removeObject(forKey: Self.legacyKey)
      }
    } else {
      tokens = [:]
      needsDefaults = true
    }
    let savedOrder = defaults.stringArray(forKey: Self.orderKey) ?? order
    let defaultIDs = (Self.defaults + [Self.weth]).map { "1:\($0)" }
    let known = Set(savedOrder)
    order = savedOrder.filter { tokens[$0] != nil }
      + defaultIDs.filter { tokens[$0] != nil && !known.contains($0) }
      + tokens.keys.filter { !known.contains($0) && !defaultIDs.contains($0) }.sorted()
  }

  func contains(_ token: DiscoverToken) -> Bool { tokens[token.id] != nil }

  func toggle(_ token: DiscoverToken) {
    if tokens[token.id] != nil {
      tokens.removeValue(forKey: token.id)
      order.removeAll { $0 == token.id }
    } else {
      tokens[token.id] = token
      order.append(token.id)
    }
    if loadingDefaults { changedDuringLoad.insert(token.id) }
    persist()
  }

  func loadDefaults() async {
    guard needsDefaults, !loadingDefaults else { return }
    loadingDefaults = true
    changedDuringLoad.removeAll()
    defer { loadingDefaults = false }
    let addresses = Self.defaults + (AppEnvironment.isTest ? [Self.weth] : [])
    let fetched = await withTaskGroup(of: DiscoverToken?.self, returning: [DiscoverToken].self) { group in
      for address in addresses {
        group.addTask {
          let search = address == "eth" ? Self.weth : address
          var components = URLComponents(string: Env.tokenSearchURL + "/v3/tokens/")
          components?.queryItems = [URLQueryItem(name: "query", value: search)]
          guard let url = components?.url else { return nil }
          var request = URLRequest(url: url)
          request.setValue("application/json", forHTTPHeaderField: "Accept")
          struct Response: Decodable { let data: [DiscoverToken] }
          guard let response: Response = try? await decodeSuccessfulResponse(request),
                let token = response.data.first(where: { $0.chainId == 1 && $0.address.lowercased() == search }) else { return nil }
          return address == "eth" ? token.asNativeEthereum() : token
        }
      }
      var result: [DiscoverToken] = []
      for await token in group {
        if let token { result.append(token) }
      }
      return result
    }
    guard !fetched.isEmpty else { return }
    // RN inserts metadata as its parallel fetches finish; preserve intervening user edits.
    for token in fetched where tokens[token.id] == nil && !changedDuringLoad.contains(token.id) {
      tokens[token.id] = token
      order.append(token.id)
    }
    if fetched.count == addresses.count { needsDefaults = false }
    persist()
  }

  private func persist() {
    if let data = try? JSONEncoder().encode(tokens) { UserDefaults.standard.set(data, forKey: Self.key) }
    UserDefaults.standard.set(order, forKey: Self.orderKey)
  }
}
