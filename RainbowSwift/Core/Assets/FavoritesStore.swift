import Foundation
import Observation

struct PersistedToken: Codable {
  struct Price: Codable { let value: Double?; let relativeChange24h: Double? }
  struct Colors: Codable { let primary: String?; let fallback: String?; let shadow: String? }
  struct Network: Codable { let address: String; let decimals: Int }
  struct Bridging: Codable {
    let isBridgeable: Bool?
    let bridgeable: Bool?
    let networks: [String: Bool]?
  }
  let address: String
  let chainId: Int
  let name: String
  let symbol: String
  let iconURL: String?
  let decimals: Int
  let type: String?
  let price: Price?
  let colors: Colors?
  let isVerified: Bool
  let highLiquidity: Bool
  let isRainbowCurated: Bool
  let isNativeAsset: Bool
  let marketCap: Double?
  let networks: [String: Network]?
  let bridging: Bridging?

  init(_ token: DiscoverToken) {
    address = token.address; chainId = token.chainId; name = token.name; symbol = token.symbol
    iconURL = token.iconURL; decimals = token.decimals; type = token.type
    price = token.price.map { Price(value: $0.value, relativeChange24h: $0.relative_change_24h) }
    colors = token.colors.map { Colors(primary: $0.primary, fallback: $0.fallback, shadow: $0.shadow) }
    isVerified = token.isVerified; highLiquidity = token.highLiquidity
    isRainbowCurated = token.isRainbowCurated; isNativeAsset = token.isNativeAsset
    marketCap = token.market?.market_cap?.value
    networks = token.networks?.mapValues { Network(address: $0.address, decimals: $0.decimals) }
    bridging = token.bridging.map { Bridging(isBridgeable: $0.isBridgeable, bridgeable: $0.bridgeable, networks: $0.networks?.mapValues(\.bridgeable)) }
  }

  var token: DiscoverToken {
    DiscoverToken(address: address, chainId: chainId, name: name, symbol: symbol, iconURL: iconURL,
      decimals: decimals, type: type,
      price: price.map { DiscoverToken.Price(value: $0.value, relative_change_24h: $0.relativeChange24h) },
      colors: colors.map { DiscoverToken.Colors(primary: $0.primary, fallback: $0.fallback, shadow: $0.shadow) },
      isVerified: isVerified, highLiquidity: highLiquidity, isRainbowCurated: isRainbowCurated,
      isNativeAsset: isNativeAsset,
      market: marketCap.map { DiscoverToken.Market(market_cap: .init(value: $0)) },
      networks: networks?.mapValues { DiscoverToken.Network(address: $0.address, decimals: $0.decimals) },
      bridging: bridging.map { DiscoverToken.Bridging(isBridgeable: $0.isBridgeable, bridgeable: $0.bridgeable,
        networks: $0.networks?.mapValues { DiscoverToken.Bridging.Chain(bridgeable: $0) }) })
  }
}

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
       let saved = try? JSONDecoder().decode([String: PersistedToken].self, from: data) {
      tokens = saved.mapValues(\.token)
      // RN resources/favorites.ts:24-26,121 includes and reloads WETH in tests.
      needsDefaults = defaults.bool(forKey: Self.incompleteKey) || (AppEnvironment.isTest && saved["1:\(Self.weth)"] == nil)
    } else if let data = defaults.data(forKey: Self.legacyKey),
              let saved = try? JSONDecoder().decode([DiscoverToken].self, from: data) {
      tokens = Dictionary(saved.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
      order = saved.map(\.id)
      needsDefaults = false
      if let migrated = try? JSONEncoder().encode(tokens.mapValues(PersistedToken.init)) {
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
    // RN resources/favorites.ts:24-26 adds WETH to test defaults.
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
    // RN resources/favorites.ts:24-26 adds WETH to test defaults.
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
      }
    }
    if revision == currentRevision { persist() }
  }

  // externalAssetsQuery.ts:69–81 and metadata.graphql:312–328.
  private static func fetchMetadata(address: String, chainId: Int) async -> DiscoverToken? {
    let query = "query externalToken($address: String!, $chainId: Int!, $currency: String) { token(address: $address, chainID: $chainId, currency: $currency) { colors { fallback primary shadow } decimals iconUrl name networks transferable price { relativeChange24h value } symbol type } }"
    do {
      let tokenData: [String: Any]?
      do {
        tokenData = try await ExternalTokenCache.fetch(address: address, chainID: chainId, currency: "USD", query: query)
      } catch {
        NSLog("Failed to refresh favorites: %@", String(describing: error))
        tokenData = ExternalTokenCache.cached(address: address, chainID: chainId, currency: "USD", query: query)
      }
      guard var token = tokenData else { return nil }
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
    } catch {
      NSLog("Failed to refresh favorites: %@", String(describing: error))
      return nil
    }
  }

  private func persist() {
    if let data = try? JSONEncoder().encode(tokens.mapValues(PersistedToken.init)) { UserDefaults.standard.set(data, forKey: Self.key) }
    UserDefaults.standard.set(order, forKey: Self.orderKey)
  }
}
