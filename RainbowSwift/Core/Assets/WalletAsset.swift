import Foundation

/// A user-held asset ready for display, ported from `transformUserAssetToParsedSearchAsset`
/// (src/state/assets/utils.ts) and `isNativeAsset` (src/handlers/assets.ts). USD only.
struct WalletAsset: Identifiable, Hashable, Codable {
  /// `${address}_${chainId}` (getUniqueId).
  let id: String
  let address: String
  let chainId: Int
  let chainName: String?
  let symbol: String
  let name: String
  let decimals: Int
  /// Backend asset classification (e.g. "stablecoin"); used by swap amount formatting.
  var type: String?
  let iconURL: URL?
  let primaryColor: String?
  let isNativeAsset: Bool
  /// Chain badge (network icons.badgeURL); RainbowCoinIcon shows it only off mainnet.
  let chainBadgeURL: URL?
  let priceUSD: Double?
  var nativePrice: Decimal? = nil
  var priceChangedAt: String?
  var transferable: Bool? = nil
  var creationDate: Date? = nil
  var mainnetAddress: String? = nil
  var networks: [Int: String]? = nil
  /// Percent, e.g. -1.38 (asset.price.relativeChange24h).
  let relativeChange24h: Double?
  /// Decimal balance (convertRawAmountToDecimalFormat).
  let amount: Decimal
  /// convertAmountToBalanceDisplay → "1,234.568 ETH"
  let balanceDisplay: String
  /// userAsset.value
  let nativeValue: Decimal
  /// convertAmountAndPriceToNativeDisplay(1, value, 'USD') → "$1,234.56"
  let nativeDisplay: String
  let smallBalance: Bool

  // EthCard.tsx:40-53,83-89: external mainnet ETH opens the same asset sheet without a wallet balance.
  init(externalETHPrice price: Double, change: Double?) {
    id = "eth_1"
    address = "eth"
    chainId = 1
    chainName = "mainnet"
    symbol = "ETH"
    name = "Ethereum"
    decimals = 18
    type = "native"
    iconURL = URL(string: "https://rainbowme-res.cloudinary.com/image/upload/v1668565116/assets/ethereum/eth.png")
    primaryColor = nil
    isNativeAsset = true
    chainBadgeURL = nil
    priceUSD = price
    relativeChange24h = change
    amount = 0
    balanceDisplay = AmountFormatting.balanceDisplay(0, decimals: 18, symbol: "ETH")
    nativeValue = 0
    nativeDisplay = AmountFormatting.nativeDisplay(0)
    smallBalance = false
  }

  init(_ userAsset: UserAsset, networks: [Int: BackendNetwork]) {
    let asset = userAsset.asset
    let chainId = asset.chainId.value
    let network = networks[chainId]
    let displayDecimals = asset.decimals ?? 18
    let amount = AmountFormatting.decimalAmount(raw: userAsset.quantity, decimals: displayDecimals)
    let value = Decimal(string: userAsset.value) ?? 0

    id = "\(asset.address)_\(chainId)"
    address = asset.address
    self.chainId = chainId
    chainName = asset.network
    symbol = asset.symbol
    name = asset.name
    decimals = displayDecimals
    type = asset.type
    iconURL = asset.iconUrl.flatMap(URL.init(string:))
    primaryColor = asset.colors?.primary ?? asset.colors?.fallback
    isNativeAsset = network?.nativeAsset.map { $0.address.lowercased() == asset.address.lowercased() } ?? false
    chainBadgeURL = network?.icons?.badgeURL.flatMap(URL.init(string:))
    priceUSD = asset.price?.value
    nativePrice = asset.price?.value.map { Decimal($0) }
    priceChangedAt = asset.price?.changedAt
    transferable = asset.transferable
    mainnetAddress = asset.networks?["1"]?.address ?? asset.mainnetAddress
    creationDate = Self.parseCreationDate(asset.creationDate)
    self.networks = asset.networks.map { entries in
      Dictionary(entries.compactMap { key, value in Int(key).map { ($0, value.address) } }, uniquingKeysWith: { first, _ in first })
    }
    relativeChange24h = asset.price?.relativeChange24h
    self.amount = amount
    balanceDisplay = AmountFormatting.balanceDisplay(amount, decimals: displayDecimals, symbol: asset.symbol)
    nativeValue = value
    nativeDisplay = AmountFormatting.nativeDisplay(value)
    smallBalance = userAsset.smallBalance ?? false
  }

  /// An asset the wallet does not hold (zero balance), e.g. a swap output target built from token metadata
  /// (buildSyntheticRnbwSourceAsset / navigateToBuyRnbw.ts:4-8 pass such assets to the swap screen).
  init(token address: String, chainId: Int, chainName: String?, symbol: String, name: String, decimals: Int,
       iconURL: URL?, primaryColor: String?, isNativeAsset: Bool = false, chainBadgeURL: URL? = nil,
       priceUSD: Double? = nil, relativeChange24h: Double? = nil, type: String? = nil,
       transferable: Bool? = nil, creationDate: Date? = nil, networks: [Int: String]? = nil) {
    id = "\(address)_\(chainId)"
    self.address = address
    self.chainId = chainId
    self.chainName = chainName
    self.symbol = symbol
    self.name = name
    self.decimals = decimals
    self.type = type
    self.transferable = transferable
    self.creationDate = creationDate
    self.mainnetAddress = networks?[1]
    self.networks = networks
    self.iconURL = iconURL
    self.primaryColor = primaryColor
    self.isNativeAsset = isNativeAsset
    self.chainBadgeURL = chainBadgeURL
    self.priceUSD = priceUSD
    self.relativeChange24h = relativeChange24h
    amount = 0
    balanceDisplay = AmountFormatting.balanceDisplay(0, decimals: decimals, symbol: symbol)
    nativeValue = 0
    nativeDisplay = AmountFormatting.nativeDisplay(0)
    smallBalance = false
  }

  // ExpandedAssetSheetContext.tsx:188-198 merges external token metadata over the basic asset.
  func mergingExternalToken(_ token: [String: Any], currency: String) -> WalletAsset {
    WalletAsset(base: self, externalToken: token, currency: currency)
  }

  private init(base: WalletAsset, externalToken token: [String: Any], currency: String) {
    let colors = token["colors"] as? [String: Any]
    let price = token["price"] as? [String: Any]
    let value = (price?["value"] as? NSNumber)?.doubleValue
    let externalNetworks = (token["networks"] as? [String: Any]).map { entries in
      Dictionary(entries.compactMap { key, value -> (Int, String)? in
        guard let chain = Int(key), let network = value as? [String: Any],
              let address = network["address"] as? String else { return nil }
        return (chain, address)
      }, uniquingKeysWith: { first, _ in first })
    }
    id = base.id
    address = base.address
    chainId = base.chainId
    chainName = base.chainName
    symbol = token["symbol"] as? String ?? base.symbol
    name = token["name"] as? String ?? base.name
    decimals = (token["decimals"] as? Int) ?? base.decimals
    type = token["type"] as? String ?? base.type
    iconURL = (token["iconUrl"] as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) } ?? base.iconURL
    primaryColor = (colors?["primary"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? base.primaryColor
    isNativeAsset = base.isNativeAsset
    chainBadgeURL = base.chainBadgeURL
    priceUSD = currency == "USD" ? (value ?? base.priceUSD) : base.priceUSD
    nativePrice = value.map { Decimal($0) } ?? base.nativePrice
    priceChangedAt = base.priceChangedAt
    transferable = token["transferable"] as? Bool ?? base.transferable
    creationDate = base.creationDate
    networks = externalNetworks ?? base.networks
    mainnetAddress = externalNetworks?[1] ?? base.mainnetAddress
    relativeChange24h = (price?["relativeChange24h"] as? NSNumber)?.doubleValue ?? base.relativeChange24h
    amount = base.amount
    balanceDisplay = base.balanceDisplay
    nativeValue = base.nativeValue
    nativeDisplay = base.nativeDisplay
    smallBalance = base.smallBalance
  }

  static func parseCreationDate(_ value: String?) -> Date? {
    guard let value, !value.hasPrefix("0001-01-") else { return nil }
    if let date = ISO8601DateFormatter().date(from: value) { return date }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z zzz"
    return formatter.date(from: value)
  }
}
