import Foundation

enum EthereumAssetMetadata {
  static let address = "eth"
  static let chainID = 1
  static let name = "Ethereum"
  static let symbol = "ETH"
  static let decimals = 18
  static let iconURL = "https://rainbowme-res.cloudinary.com/image/upload/v1668565116/assets/ethereum/eth.png"
}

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
    id = "\(EthereumAssetMetadata.address)_\(EthereumAssetMetadata.chainID)"
    address = EthereumAssetMetadata.address
    chainId = EthereumAssetMetadata.chainID
    chainName = "mainnet"
    symbol = EthereumAssetMetadata.symbol
    name = EthereumAssetMetadata.name
    decimals = EthereumAssetMetadata.decimals
    type = "native"
    iconURL = URL(string: EthereumAssetMetadata.iconURL)
    primaryColor = nil
    isNativeAsset = true
    chainBadgeURL = nil
    priceUSD = price
    relativeChange24h = change
    amount = 0
    balanceDisplay = AmountFormatting.balanceDisplay(0, decimals: EthereumAssetMetadata.decimals, symbol: EthereumAssetMetadata.symbol)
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


  static func parseCreationDate(_ value: String?) -> Date? {
    guard let value, !value.hasPrefix("0001-01-") else { return nil }
    if let date = ISO8601DateFormatter().date(from: value) { return date }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss Z zzz"
    return formatter.date(from: value)
  }
}
