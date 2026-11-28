// Port of src/screens/expandedAssetSheet/context/ExpandedAssetSheetContext.tsx
import Foundation

extension WalletAsset {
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
}
