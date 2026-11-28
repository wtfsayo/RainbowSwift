// Port of src/features/perps/utils/orders.ts
// src/features/perps/utils/{orders.ts,formatOrderPrice.ts,calculateLiquidationPrice.ts,calculateMaxMarginForLeverage.ts}.
import Foundation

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
    let multiplier = PerpsRules.marketPriceMultiplier
    let price = try decimal(price)
    let limit = try formatPrice(isBuy ? price * multiplier : price / multiplier, sizeDecimals: sizeDecimals, assetID: assetID)
    let roundedSize = rounded(try decimal(size), places: sizeDecimals)
    guard roundedSize > 0 else { throw Failure.invalidAmount }
    var fields: [(String, HyperliquidValue)] = [("a", .uint(assetID)), ("b", .bool(isBuy)), ("p", .string(limit)), ("s", .string(AmountFormatting.plainString(roundedSize))), ("r", .bool(reduceOnly)), ("t", .map([("limit", .map([("tif", .string("FrontendMarket"))]))]))]
    if let cloid { fields.append(("c", .string(cloid))) }
    return .map(fields)
  }


  static func trigger(assetID: UInt64, positionIsLong: Bool, triggerPrice: String, sizeDecimals: Int, takeProfit: Bool) throws -> HyperliquidValue {
    let formatted = try formatPrice(decimal(triggerPrice), sizeDecimals: sizeDecimals, assetID: assetID)
    return .map([("a", .uint(assetID)), ("b", .bool(!positionIsLong)), ("p", .string(formatted)), ("s", .string("0")), ("r", .bool(true)), ("t", .map([("trigger", .map([("isMarket", .bool(true)), ("triggerPx", .string(formatted)), ("tpsl", .string(takeProfit ? "tp" : "sl"))]))]))])
  }

  static func positionSize(margin: String, leverage: Int, price: String, sizeDecimals: Int, assetID: UInt64) throws -> String {
    guard leverage > 0 else { throw Failure.invalidAmount }
    let formattedPrice = try decimal(formatPrice(decimal(price), sizeDecimals: sizeDecimals, assetID: assetID))
    let size = rounded(try decimal(margin) * Decimal(leverage) / formattedPrice, places: sizeDecimals)
    guard size > 0 else { throw Failure.invalidAmount }
    return AmountFormatting.plainString(size)
  }

}
