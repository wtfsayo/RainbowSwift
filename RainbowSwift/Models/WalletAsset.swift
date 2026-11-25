import Foundation

/// A user-held asset ready for display, ported from `transformUserAssetToParsedSearchAsset`
/// (src/state/assets/utils.ts) and `isNativeAsset` (src/handlers/assets.ts). USD only.
struct WalletAsset: Identifiable, Hashable {
  /// `${address}_${chainId}` (getUniqueId).
  let id: String
  let address: String
  let chainId: Int
  let chainName: String?
  let symbol: String
  let name: String
  let decimals: Int
  let iconURL: URL?
  let primaryColor: String?
  let isNativeAsset: Bool
  /// Chain badge (network icons.badgeURL); RainbowCoinIcon shows it only off mainnet.
  let chainBadgeURL: URL?
  let priceUSD: Double?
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

  init(_ userAsset: UserAsset, networks: [Int: BackendNetwork]) {
    let asset = userAsset.asset
    let chainId = asset.chainId.value
    let network = networks[chainId]
    let amount = AmountFormatting.decimalAmount(raw: userAsset.quantity, decimals: asset.decimals)
    let value = Decimal(string: userAsset.value) ?? 0

    id = "\(asset.address)_\(chainId)"
    address = asset.address
    self.chainId = chainId
    chainName = asset.network
    symbol = asset.symbol
    name = asset.name
    decimals = asset.decimals
    iconURL = asset.iconUrl.flatMap(URL.init(string:))
    primaryColor = asset.colors?.primary ?? asset.colors?.fallback
    isNativeAsset = network?.nativeAsset.map { $0.address.lowercased() == asset.address.lowercased() } ?? false
    chainBadgeURL = network?.icons?.badgeURL.flatMap(URL.init(string:))
    priceUSD = asset.price?.value
    relativeChange24h = asset.price?.relativeChange24h
    self.amount = amount
    balanceDisplay = AmountFormatting.balanceDisplay(amount, decimals: asset.decimals, symbol: asset.symbol)
    nativeValue = value
    nativeDisplay = AmountFormatting.nativeDisplayUSD(value)
    smallBalance = userAsset.smallBalance ?? false
  }
}
