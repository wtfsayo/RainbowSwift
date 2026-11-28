import Foundation
import Observation

struct DiscoverToken: Codable, Identifiable {
  struct Market: Codable {
    struct Capitalization: Codable { let value: Double? }
    let market_cap: Capitalization?
  }
  struct Price: Codable {
    let value: Double?
    let relative_change_24h: Double?
  }
  struct Colors: Codable {
    let primary: String?
    let fallback: String?
    let shadow: String?
  }
  struct Network: Codable { let address: String; let decimals: Int }
  struct Bridging: Codable {
    struct Chain: Codable { let bridgeable: Bool }
    let isBridgeable: Bool?
    let bridgeable: Bool?
    let networks: [String: Chain]?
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
  let market: Market?
  let networks: [String: Network]?
  let bridging: Bridging?

  var id: String { "\(chainId):\(address.lowercased())" }

  enum CodingKeys: String, CodingKey {
    case address, chainId, name, symbol, decimals, type, price, colors, isVerified, highLiquidity, isRainbowCurated, isNativeAsset, market, networks, bridging
    case iconURL = "icon_url"
  }

  init(address: String, chainId: Int, name: String, symbol: String, decimals: Int) {
    self.address = address; self.chainId = chainId; self.name = name; self.symbol = symbol
    self.decimals = decimals; type = nil; price = nil; colors = nil; iconURL = nil; isVerified = false; highLiquidity = false
    isRainbowCurated = false; isNativeAsset = false; market = nil
    networks = nil; bridging = nil
  }

  func asNativeEthereum() -> DiscoverToken {
    DiscoverToken(address: EthereumAssetMetadata.address, chainId: EthereumAssetMetadata.chainID, name: EthereumAssetMetadata.name, symbol: EthereumAssetMetadata.symbol, iconURL: EthereumAssetMetadata.iconURL, decimals: EthereumAssetMetadata.decimals, type: type, price: price, colors: colors, isVerified: true, highLiquidity: highLiquidity, isRainbowCurated: isRainbowCurated, isNativeAsset: true, market: market, networks: nil, bridging: nil)
  }

  private init(address: String, chainId: Int, name: String, symbol: String, iconURL: String?, decimals: Int, type: String?, price: Price?, colors: Colors?,
               isVerified: Bool, highLiquidity: Bool, isRainbowCurated: Bool, isNativeAsset: Bool, market: Market?,
               networks: [String: Network]?, bridging: Bridging?) {
    self.address = address; self.chainId = chainId; self.name = name; self.symbol = symbol
    self.iconURL = iconURL; self.decimals = decimals; self.isVerified = isVerified
    self.type = type; self.price = price; self.colors = colors
    self.highLiquidity = highLiquidity; self.isRainbowCurated = isRainbowCurated
    self.isNativeAsset = isNativeAsset; self.market = market
    self.networks = networks; self.bridging = bridging
  }

  init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    address = try values.decode(String.self, forKey: .address)
    chainId = try values.decode(LossyInt.self, forKey: .chainId).value
    name = try values.decode(String.self, forKey: .name)
    symbol = try values.decode(String.self, forKey: .symbol)
    iconURL = try values.decodeIfPresent(String.self, forKey: .iconURL)
    decimals = try values.decodeIfPresent(Int.self, forKey: .decimals) ?? 0
    type = try values.decodeIfPresent(String.self, forKey: .type)
    price = try values.decodeIfPresent(Price.self, forKey: .price)
    colors = try values.decodeIfPresent(Colors.self, forKey: .colors)
    isVerified = try values.decodeIfPresent(Bool.self, forKey: .isVerified) ?? false
    highLiquidity = try values.decodeIfPresent(Bool.self, forKey: .highLiquidity) ?? false
    isRainbowCurated = try values.decodeIfPresent(Bool.self, forKey: .isRainbowCurated) ?? false
    isNativeAsset = try values.decodeIfPresent(Bool.self, forKey: .isNativeAsset) ?? false
    market = try values.decodeIfPresent(Market.self, forKey: .market)
    networks = try values.decodeIfPresent([String: Network].self, forKey: .networks)
    bridging = try values.decodeIfPresent(Bridging.self, forKey: .bridging)
  }

  init(_ asset: WalletAsset) {
    self.init(address: asset.address, chainId: asset.chainId, name: asset.name, symbol: asset.symbol,
      iconURL: asset.iconURL?.absoluteString, decimals: asset.decimals, type: asset.type,
      price: asset.priceUSD.map { Price(value: $0, relative_change_24h: asset.relativeChange24h) },
      colors: asset.primaryColor.map { Colors(primary: $0, fallback: nil, shadow: nil) }, isVerified: true,
      highLiquidity: false, isRainbowCurated: false, isNativeAsset: asset.isNativeAsset,
      market: nil, networks: nil, bridging: nil)
  }

  func onNetwork(_ chainId: Int) -> DiscoverToken? {
    guard let network = networks?[String(chainId)] else { return nil }
    return DiscoverToken(address: network.address, chainId: chainId, name: name, symbol: symbol,
      iconURL: iconURL, decimals: network.decimals, type: type, price: price, colors: colors, isVerified: isVerified, highLiquidity: highLiquidity,
      isRainbowCurated: isRainbowCurated, isNativeAsset: network.address.lowercased() == "eth",
      market: market, networks: networks, bridging: bridging)
  }

  func walletAsset(networks: [Int: BackendNetwork]) -> WalletAsset {
    let asset = PlatformAsset(address: address, chainId: LossyInt(chainId), name: name, symbol: symbol,
      decimals: decimals, type: type ?? "token", iconUrl: iconURL, network: nil, verified: isVerified,
      transferable: nil, probableSpam: nil, mainnetAddress: self.networks?["1"]?.address,
      colors: colors.map { PlatformAsset.Colors(primary: $0.primary, fallback: $0.fallback, shadow: $0.shadow) },
      price: price.map { PlatformAsset.Price(value: $0.value, changedAt: nil, relativeChange24h: $0.relative_change_24h) },
      networks: self.networks?.mapValues { PlatformAsset.NetworkAddress(address: $0.address, decimals: $0.decimals) })
    return WalletAsset(UserAsset(asset: asset, quantity: "0", updatedAt: nil, value: "0", smallBalance: nil), networks: networks)
  }
}

@MainActor @Observable final class DiscoverStore {
  var tokens: [DiscoverToken] = []
  var isLoading = false
  var error: String?
  private var requestGeneration = 0
  let favoritesStore = FavoritesStore.shared
  var favorites: [DiscoverToken] { Array(favoritesStore.tokens.values) }
  var networks: [Int: BackendNetwork] = Dictionary(
    uniqueKeysWithValues: BackendNetworksStore.currentNetworks.map { ($0.id, $0) }
  )
  var selectedChain: Int?

  func loadNetworks() async {
    if let result = try? await BackendNetworksClient().fetchNetworks() {
      networks = Dictionary(uniqueKeysWithValues: result.map { ($0.id, $0) })
    }
  }

  func toggleFavorite(_ token: DiscoverToken) { favoritesStore.toggle(token) }

  func relevance(_ token: DiscoverToken, query: String) -> Double {
    let name = token.name.lowercased()
    if name.hasPrefix(query) || token.symbol.lowercased() == query { return (token.iconURL?.isEmpty == false) ? 5.1 : 5 }
    let words = name.split(separator: " ")
    if words.dropFirst().contains(where: { $0.hasPrefix(query) }) { return 4 }
    if words.contains(where: { $0.contains(query) }) { return 3 }
    return 0
  }

  func search(_ query: String) async {
    let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    requestGeneration += 1
    let generation = requestGeneration
    isLoading = true
    error = nil
    defer { if generation == requestGeneration { isLoading = false } }
    do {
      var components = URLComponents(string: Env.tokenSearchURL + "/v3/tokens" + (query.isEmpty ? "/1/" : "/"))
      components?.queryItems = query.isEmpty
        ? [URLQueryItem(name: "list", value: "verifiedAssets"), URLQueryItem(name: "query", value: "")]
        : [URLQueryItem(name: "query", value: query)]
      guard let url = components?.url else { throw URLError(.badURL) }
      var request = URLRequest(url: url)
      request.setValue("application/json", forHTTPHeaderField: "Accept")
      struct Response: Decodable { let data: [DiscoverToken] }
      let response: Response = try await decodeSuccessfulResponse(request)
      var seenAddresses = Set<String>()
      var results = response.data.compactMap { token -> DiscoverToken? in
        guard networks[token.chainId]?.enabledServices?.tokenSearch?.enabled == true else { return nil }
        let chain = token.networks?["1"] != nil ? 1 : (token.networks?.keys.compactMap(Int.init).min() ?? token.chainId)
        let result = token.onNetwork(chain) ?? token
        return seenAddresses.insert(result.address.lowercased()).inserted ? result : nil
      }
      if results.isEmpty && AddressValidation.isValidAddress(query), let imported = await importedToken(query) {
        results = [imported]
      }
      try Task.checkCancellation()
      guard generation == requestGeneration else { return }
      let normalized = query.lowercased()
      let filtered = results.filter { token in
        query.count > 2 || token.iconURL?.isEmpty == false || token.address.lowercased() == normalized || token.symbol.lowercased() == normalized
      }
      if query.isEmpty {
        tokens = filtered.filter { $0.highLiquidity && $0.isRainbowCurated && $0.iconURL?.isEmpty == false }
          .sorted { ($0.market?.market_cap?.value ?? 0) > ($1.market?.market_cap?.value ?? 0) }
      } else {
        tokens = filtered.enumerated().sorted {
          let left = relevance($0.element, query: normalized), right = relevance($1.element, query: normalized)
          return left == right ? $0.offset < $1.offset : left > right
        }.map(\.element)
      }
    } catch is CancellationError {
      return
    } catch {
      if !Task.isCancelled && generation == requestGeneration {
        tokens = []
        self.error = error.localizedDescription
      }
    }
  }

  private func importedToken(_ address: String) async -> DiscoverToken? {
    do {
      async let name = EthereumRPC.mainnetReadOnly.ethCall(to: address, data: "0x06fdde03")
      async let symbol = EthereumRPC.mainnetReadOnly.ethCall(to: address, data: "0x95d89b41")
      async let decimals = EthereumRPC.mainnetReadOnly.ethCall(to: address, data: "0x313ce567")
      let (nameHex, symbolHex, decimalsHex) = try await (name, symbol, decimals)
      guard let name = abiString(nameHex), let symbol = abiString(symbolHex),
            let number = Decimal(hexQuantity: decimalsHex),
            number >= 0, number <= 255 else { return nil }
      return DiscoverToken(address: AddressValidation.checksumAddress(address), chainId: 1,
        name: name, symbol: symbol, decimals: NSDecimalNumber(decimal: number).intValue)
    } catch { return nil }
  }

  private func abiString(_ hex: String) -> String? {
    guard hex.hasPrefix("0x"), let data = Data(hexString: String(hex.dropFirst(2))), data.count >= 64 else { return nil }
    let offset = data.prefix(32).reduce(0) { min(1_000_000, $0 * 256 + Int($1)) }
    guard offset <= data.count - 32 else { return nil }
    let length = data[offset..<(offset + 32)].reduce(0) { min(1_000_000, $0 * 256 + Int($1)) }
    guard length <= data.count - offset - 32 else { return nil }
    return String(data: data[(offset + 32)..<(offset + 32 + length)], encoding: .utf8)
  }
}
