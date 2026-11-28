// Port of src/features/perps/utils/orders.ts
// src/features/perps/utils/{orders.ts,formatOrderPrice.ts,calculateLiquidationPrice.ts,calculateMaxMarginForLeverage.ts}.
import Foundation
import Security

enum HyperliquidOrderBuilder {
  enum Failure: Error { case invalidAmount }

  private static func decimal(_ input: String) throws -> Decimal {
    let parts = input.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count <= 2, !input.isEmpty,
          parts.contains(where: { !$0.isEmpty }),
          parts.allSatisfy({ $0.allSatisfy { $0 >= "0" && $0 <= "9" } }),
          let value = Decimal(string: input, locale: Locale(identifier: "en_US_POSIX")), value > 0, !value.isNaN else { throw Failure.invalidAmount }
    return value
  }

  private static func rounded(_ value: Decimal, places: Int) -> Decimal {
    var input = value, result = Decimal()
    NSDecimalRound(&result, &input, max(0, places), .plain)
    return result
  }

  static func formatPrice(_ value: Decimal, sizeDecimals: Int, assetID: UInt64) throws -> String {
    guard value > 0, !value.isNaN, sizeDecimals >= 0 else { throw Failure.invalidAmount }
    let input = AmountFormatting.plainString(value)
    let parts = input.split(separator: ".", omittingEmptySubsequences: false)
    let places: Int
    if parts.count == 1 || parts[1].allSatisfy({ $0 == "0" }) {
      places = 0
    } else {
      let integer = parts[0].drop(while: { $0 == "0" })
      let significantPlaces: Int
      if !integer.isEmpty {
        significantPlaces = max(0, 5 - integer.count)
      } else {
        let leadingZeros = parts[1].prefix(while: { $0 == "0" }).count
        significantPlaces = leadingZeros + 5
      }
      places = min(max(0, (assetID < 10_000 ? 6 : 8) - sizeDecimals), significantPlaces)
    }
    let result = rounded(value, places: places)
    guard result > 0 else { throw Failure.invalidAmount }
    return AmountFormatting.plainString(result)
  }

  static func market(assetID: UInt64, isBuy: Bool, price: String, size: String, sizeDecimals: Int, reduceOnly: Bool, cloid: String? = nil) throws -> HyperliquidValue {
    let multiplier = Decimal(string: "1.05")!
    let price = try decimal(price)
    let limit = try formatPrice(isBuy ? price * multiplier : price / multiplier, sizeDecimals: sizeDecimals, assetID: assetID)
    let roundedSize = rounded(try decimal(size), places: sizeDecimals)
    guard roundedSize > 0 else { throw Failure.invalidAmount }
    var fields: [(String, HyperliquidValue)] = [("a", .uint(assetID)), ("b", .bool(isBuy)), ("p", .string(limit)), ("s", .string(AmountFormatting.plainString(roundedSize))), ("r", .bool(reduceOnly)), ("t", .map([("limit", .map([("tif", .string("FrontendMarket"))]))]))]
    if let cloid { fields.append(("c", .string(cloid))) }
    return .map(fields)
  }

  static func closeCloid(leverage: Int) throws -> String {
    var random = [UInt8](repeating: 0, count: 12)
    guard SecRandomCopyBytes(kSecRandomDefault, random.count, &random) == errSecSuccess else { throw Failure.invalidAmount }
    let bps = max(100, min(0xffff, min(max(leverage, 1), 656) * 100))
    return "0x7262" + String(format: "%04x", bps) + random.map { String(format: "%02x", $0) }.joined()
  }

  static func trigger(assetID: UInt64, positionIsLong: Bool, triggerPrice: String, size: String, sizeDecimals: Int, takeProfit: Bool) throws -> HyperliquidValue {
    let formatted = try formatPrice(decimal(triggerPrice), sizeDecimals: sizeDecimals, assetID: assetID)
    let orderSize: String
    if size == "0" { orderSize = "0" }
    else { orderSize = AmountFormatting.plainString(rounded(try decimal(size), places: sizeDecimals)) }
    return .map([("a", .uint(assetID)), ("b", .bool(!positionIsLong)), ("p", .string(formatted)), ("s", .string(orderSize)), ("r", .bool(true)), ("t", .map([("trigger", .map([("isMarket", .bool(true)), ("triggerPx", .string(formatted)), ("tpsl", .string(takeProfit ? "tp" : "sl"))]))]))])
  }

  static func positionSize(margin: String, leverage: Int, price: String, sizeDecimals: Int, assetID: UInt64) throws -> String {
    guard leverage > 0 else { throw Failure.invalidAmount }
    let formattedPrice = try decimal(formatPrice(decimal(price), sizeDecimals: sizeDecimals, assetID: assetID))
    let size = rounded(try decimal(margin) * Decimal(leverage) / formattedPrice, places: sizeDecimals)
    guard size > 0 else { throw Failure.invalidAmount }
    return AmountFormatting.plainString(size)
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
    guard margin > 0, entry > 0, leverage > 1 else { return nil }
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
