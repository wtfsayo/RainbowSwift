import Foundation

enum WalletAssetGrouping {
  static func group(_ assets: [WalletAsset], pinned: Set<String>, currency: String) -> (above: [WalletAsset], below: [WalletAsset]) {
    let pinnedAssets = assets.filter { pinned.contains($0.id) }
    let threshold: Decimal = switch currency {
    case "ETH": Decimal(string: "0.003")!
    case "CNY": 5
    case "KRW": 1000
    case "RUB", "INR": 75
    case "JPY": 100
    case "TRY": 8
    case "NZD": Decimal(string: "1.5")!
    case "ZAR": 15
    default: 1
    }
    let standard = assets.filter { !pinned.contains($0.id) && $0.nativeValue > threshold }
    let small = assets.filter { !pinned.contains($0.id) && $0.nativeValue <= threshold }
    let regular = pinnedAssets + standard
    let count = max(pinnedAssets.count, 5)
    if regular.isEmpty { return (Array(small.prefix(5)), Array(small.dropFirst(5))) }
    return (Array(regular.prefix(count)), Array(regular.dropFirst(count)) + small)
  }
}
