// Port of src/features/perps/utils/orders.ts
import Foundation
import Security

enum PerpsRules {
  static let minimumNotional = Decimal(string: "10.1")!
  static let maxSlippagePercent = 5
  static var marketPriceMultiplier: Decimal { 1 + Decimal(maxSlippagePercent) / 100 }
  static let builderAddress = "0x60dc8e3dad2e4e0738e813b9cb09b9c00b5e0fc9"
  static let builderFee: UInt64 = 50

  static func deployer(_ dex: String, fallback: String?) -> (name: String, logo: String?) {
    switch dex {
    case "": return ("Hyperliquid", "HyperliquidLogo")
    case "xyz": return ("Trade XYZ", "PerpsDeployerXYZ")
    case "para": return ("Paragon", "PerpsDeployerPara")
    case "io": return ("Entropy", "PerpsDeployerIO")
    case "mkts": return ("Markets by Kinetiq", "PerpsDeployerMkts")
    default: return (fallback ?? dex, nil)
    }
  }

  enum TriggerKind { case takeProfit, stopLoss }

  static func initialTrigger<T: Numeric & Comparable>(
    current: T, liquidation: T?, isLong: Bool, takeProfit: Bool,
    upper: T, lower: T, upperBuffer: T, lowerBuffer: T, midpoint: (T, T) -> T
  ) -> T {
    let ideal = current * (isLong == takeProfit ? upper : lower)
    guard !takeProfit, let liquidation, liquidation > .zero else { return ideal }
    let buffer = liquidation * (isLong ? upperBuffer : lowerBuffer)
    return (isLong ? ideal < buffer : ideal > buffer) ? midpoint(current, liquidation) : ideal
  }

  static func triggerKind(_ orderType: String, knownOnly: Bool = false) -> TriggerKind? {
    if knownOnly {
      switch orderType {
      case "Take Profit Limit", "Take Profit Market": return .takeProfit
      case "Stop Limit", "Stop Market": return .stopLoss
      default: return nil
      }
    }
    if orderType.contains("Take Profit") { return .takeProfit }
    if orderType.contains("Stop") { return .stopLoss }
    return nil
  }

  static func triggerIsValid(target: Decimal, current: Decimal, isLong: Bool, takeProfit: Bool, liquidation: Decimal?, allowsEqualBelow: Bool = false) -> Bool {
    let above = isLong == takeProfit
    guard target > 0, current > 0, (above ? target > current : (allowsEqualBelow ? target <= current : target < current)) else { return false }
    guard !takeProfit, let liquidation, liquidation > 0 else { return true }
    return isLong ? target > liquidation : target < liquidation
  }

  static func formatTriggerInput(_ text: String, sizeDecimals: Int) -> String {
    let cleaned = text.filter { $0 == "." || ($0 >= "0" && $0 <= "9") }
    guard !cleaned.isEmpty else { return "" }
    let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
    let integer = String(parts[0].drop(while: { $0 == "0" }))
    let whole = integer.isEmpty ? "0" : integer
    guard parts.count > 1 else { return whole }
    var decimals = String(parts.dropFirst().joined().prefix(max(0, 6 - sizeDecimals)))
    if !decimals.allSatisfy({ $0 == "0" }) {
      if whole != "0" {
        if whole.count >= 5 { return whole }
        decimals = String(decimals.prefix(5 - whole.count))
      } else {
        let zeros = decimals.prefix(while: { $0 == "0" }).count
        decimals = String(decimals.prefix(zeros + 5))
      }
    }
    return whole + "." + decimals
  }

  static func equity(_ position: PerpsClearinghouse.PositionEntry.Position) -> Decimal {
    let margin = perpsDecimal(position.marginUsed)
    return margin + (position.leverage.type == "isolated" ? 0 : perpsDecimal(position.unrealizedPnl))
  }

  static func entryPrice(_ fill: PerpsFill) -> Decimal? {
    let pnl = perpsDecimal(fill.closedPnl), size = perpsDecimal(fill.sz)
    guard pnl != 0, size != 0 else { return nil }
    return perpsDecimal(fill.px) - pnl / (fill.side == "B" ? -size : size)
  }
  static var builderFeeRate: String { "\(AmountFormatting.plainString(Decimal(builderFee) / 10_000))%" }

  static func closeCloid(leverage: Int) throws -> String {
    var random = [UInt8](repeating: 0, count: 12)
    guard SecRandomCopyBytes(kSecRandomDefault, random.count, &random) == errSecSuccess else { throw HyperliquidOrderBuilder.Failure.invalidAmount }
    let bps = max(100, min(0xffff, min(max(leverage, 1), 656) * 100))
    return "0x7262" + String(format: "%04x", bps) + random.map { String(format: "%02x", $0) }.joined()
  }

  static func leverage(cloid: String) -> Decimal? {
    guard cloid.count == 34, cloid.lowercased().hasPrefix("0x7262") else { return nil }
    let start = cloid.index(cloid.startIndex, offsetBy: 6)
    let end = cloid.index(start, offsetBy: 4)
    guard let bps = Int(cloid[start..<end], radix: 16), bps >= 100 else { return nil }
    return Decimal(bps) / 100
  }

  static func maxMargin(market: PerpsMarket, leverage: Int) -> Decimal? {
    guard leverage > 0 else { return nil }
    let tiers = market.marginTiers.sorted { $0.maxLeverage > $1.maxLeverage }
    guard let tier = tiers.first(where: { leverage <= $0.maxLeverage }),
          let next = tiers.first(where: { $0.maxLeverage < tier.maxLeverage }),
          let bound = Decimal(string: next.lowerBound) else { return nil }
    return bound / Decimal(leverage)
  }

  static func liquidationPrice(market: PerpsMarket, margin: Decimal, entry: Decimal, leverage: Int, isLong: Bool) -> Decimal? {
    guard entry > 0, leverage > 1 else { return nil }
    // calculateLiquidationPrice.ts:83-84,134 returns zero when no liquidation price can be calculated.
    guard margin > 0 else { return 0 }
    let notional = margin * entry
    let tier = market.marginTiers.first { tier in
      guard let bound = Decimal(string: tier.lowerBound) else { return false }
      return notional >= bound
    }
    let maxLeverage = tier?.maxLeverage ?? market.marginTiers.first?.maxLeverage ?? market.asset.maxLeverage
    guard maxLeverage > 0 else { return nil }
    let size = margin * Decimal(leverage) / entry
    let side: Decimal = isLong ? 1 : -1
    let maintenance = Decimal(maxLeverage) * 2
    let correction = 1 - side / maintenance
    guard size > 0, correction != 0 else { return nil }
    let price = entry - (side * (margin - size * entry / maintenance) / size / correction)
    return price > 0 && price <= Decimal(1_000_000_000_000_000 as Int64) ? price : 0
  }
}

extension Preference where Value == String {
  static var perpsMarketSortOrder: Self { Self(key: "perpsMarketSortOrder", defaultValue: "") }
}

extension Preference where Value == Bool {
  static var hasSeenPerpsExplainSheet: Self { Self(key: "hasSeenPerpsExplainSheet", defaultValue: false) }
  static var dismissedPerpsFeatureCard: Self { Self(key: "dismissed-perps-feature-card", defaultValue: false) }
  static var perpsIndicators: Self { Self(key: "chartSettings.perpsIndicators", defaultValue: true) }
}
