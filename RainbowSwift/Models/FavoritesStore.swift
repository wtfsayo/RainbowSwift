import Foundation
import Observation

@MainActor @Observable final class FavoritesStore {
  static let shared = FavoritesStore()
  private static let key = "favoritedTokens"
  private static let orderKey = "favoritedTokensOrder"
  private static let incompleteKey = "favoritedTokensDefaultsIncomplete"
  private static let changedKey = "favoritedTokensDefaultsChanged"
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
  private var refreshingMetadata = false
  private var revision = 0

  private var changedDuringLoad: Set<String> = []
  private init() {
    order = []
    let defaults = UserDefaults.standard
    changedDuringLoad = Set(defaults.stringArray(forKey: Self.changedKey) ?? [])
    if let data = defaults.data(forKey: Self.key),
       let saved = try? JSONDecoder().decode([String: DiscoverToken].self, from: data) {
      tokens = saved
      needsDefaults = defaults.bool(forKey: Self.incompleteKey) || (AppEnvironment.isTest && saved["1:\(Self.weth)"] == nil)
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

  var pendingFavoriteIDs: [String] {
    guard needsDefaults else { return [] }
    let addresses = ["eth", Self.defaults[0]] + (AppEnvironment.isTest ? [Self.weth] : []) + Array(Self.defaults[2...3])
    return addresses.map { "1:\($0)" }.filter { !changedDuringLoad.contains($0) }
  }

  private func favoriteID(for token: DiscoverToken) -> String? {
    if tokens[token.id] != nil { return token.id }
    if let saved = tokens.values.first(where: { $0.onNetwork(token.chainId)?.id == token.id }) { return saved.id }
    let mainnetAddress = token.networks?["1"]?.address.lowercased() ?? (token.chainId == 1 ? token.address.lowercased() : "")
    let id = "1:\(mainnetAddress)"
    return pendingFavoriteIDs.contains(id) ? id : nil
  }

  func contains(_ token: DiscoverToken) -> Bool { favoriteID(for: token) != nil }

  func toggle(_ token: DiscoverToken) {
    revision += 1
    if let id = favoriteID(for: token) {
      tokens.removeValue(forKey: id)
      order.removeAll { $0 == id }
      if loadingDefaults || needsDefaults { changedDuringLoad.insert(id) }
    } else {
      tokens[token.id] = token
      order.append(token.id)
      if loadingDefaults || needsDefaults { changedDuringLoad.insert(token.id) }
    }
    if loadingDefaults || needsDefaults {
      UserDefaults.standard.set(Array(changedDuringLoad), forKey: Self.changedKey)
    }
    persist()
  }

  func loadDefaults() async {
    guard !loadingDefaults else { return }
    if !needsDefaults {
      await refreshMetadata()
      return
    }
    loadingDefaults = true
    UserDefaults.standard.set(true, forKey: Self.incompleteKey)
    defer { loadingDefaults = false }
    let addresses = Self.defaults + (AppEnvironment.isTest ? [Self.weth] : [])
    let fetched = await withTaskGroup(of: DiscoverToken?.self, returning: Int.self) { group in
      for address in addresses {
        group.addTask { await Self.fetchMetadata(address: address, chainId: 1) }
      }
      var count = 0
      for await token in group {
        guard let token else { continue }
        count += 1
        if !changedDuringLoad.contains(token.id) {
          if tokens[token.id] == nil {
            let defaults = pendingFavoriteIDs
            let next = defaults.firstIndex(of: token.id).flatMap { index in
              defaults.dropFirst(index + 1).first { order.contains($0) }
            }
            if let next, let index = order.firstIndex(of: next) { order.insert(token.id, at: index) }
            else { order.append(token.id) }
          }
          tokens[token.id] = token
          persist()
        }
      }
      return count
    }
    if fetched == addresses.count {
      needsDefaults = false
      UserDefaults.standard.removeObject(forKey: Self.incompleteKey)
      changedDuringLoad.removeAll()
      UserDefaults.standard.removeObject(forKey: Self.changedKey)
    }
  }

  private func refreshMetadata() async {
    guard !refreshingMetadata, !tokens.isEmpty else { return }
    refreshingMetadata = true
    defer { refreshingMetadata = false }
    let snapshot = orderedTokens
    let currentRevision = revision
    await withTaskGroup(of: DiscoverToken?.self) { group in
      for saved in snapshot {
        group.addTask { await Self.fetchMetadata(address: saved.address, chainId: saved.chainId) }
      }
      for await token in group {
        guard let token, revision == currentRevision, tokens[token.id] != nil, !Task.isCancelled else { continue }
        tokens[token.id] = token
        persist()
      }
    }
  }

  // externalAssetsQuery.ts:69–81 and metadata.graphql:312–328.
  private static func fetchMetadata(address: String, chainId: Int) async -> DiscoverToken? {
    guard let url = URL(string: Env.metadataGraphQLURL) else { return nil }
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { colors { fallback primary shadow } decimals iconUrl name networks transferable price { relativeChange24h value } symbol type } }"
    do {
      request.httpBody = try JSONSerialization.data(withJSONObject: [
        "query": query, "variables": ["address": address, "chainId": chainId, "currency": "USD"]
      ])
      let (data, response) = try await URLSession.shared.data(for: request)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
            let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let payload = root["data"] as? [String: Any],
            var token = payload["token"] as? [String: Any] else { return nil }
      token["address"] = address
      token["chainId"] = chainId
      token["icon_url"] = token["iconUrl"]
      token["isVerified"] = true
      token["isNativeAsset"] = address.lowercased() == "eth"
      if var price = token["price"] as? [String: Any] {
        price["relative_change_24h"] = price["relativeChange24h"]
        token["price"] = price
      }
      let encoded = try JSONSerialization.data(withJSONObject: token)
      return try JSONDecoder().decode(DiscoverToken.self, from: encoded)
    } catch { return nil }
  }

  private func persist() {
    if let data = try? JSONEncoder().encode(tokens) { UserDefaults.standard.set(data, forKey: Self.key) }
    UserDefaults.standard.set(order, forKey: Self.orderKey)
  }
}
