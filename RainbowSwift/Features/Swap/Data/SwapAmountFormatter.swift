// Port of src/__swaps__/utils/decimalFormatter.ts
// :16-92 and useSwapInputsController.ts:190-208.
import Foundation

enum SwapAmountFormatter {
  static func precision(_ value: Decimal, nativePrice: Decimal?, assetType: String?) -> (minimum: Int, maximum: Int) {
    let number = NSDecimalNumber(decimal: value).doubleValue
    let order = Int(floor(log10(number)))
    let price = NSDecimalNumber(decimal: nativePrice ?? 0).doubleValue
    let cents = price > 0 ? Int(round(max(0, log10(price / 0.01)))) : 6
    let fraction = AmountFormatting.plainString(value).split(separator: ".", omittingEmptySubsequences: false).dropFirst().first ?? ""
    let significant = fraction.firstIndex(where: { $0 != "0" }).map { fraction.distance(from: fraction.startIndex, to: $0) + 1 } ?? 0
    let stableMinimum = assetType == "stablecoin" ? 2 : 0
    let minimum = order < 1 ? max(stableMinimum, significant) : stableMinimum
    let maximum = order < 1 ? max(2, cents, significant + 1) : max(order > 2 ? 0 : 2, cents - order)
    return (minimum, maximum)
  }

  static func format(_ value: Decimal, nativePrice: Decimal?, assetType: String?,
                     rounding: NumberFormatter.RoundingMode, maximumAdjustment: Int = 0) -> String {
    let (minimum, maximum) = precision(value, nativePrice: nativePrice, assetType: assetType)
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.numberStyle = .decimal
    formatter.roundingMode = rounding
    formatter.minimumFractionDigits = min(20, minimum)
    formatter.maximumFractionDigits = min(20, max(minimum, maximum + maximumAdjustment))
    return formatter.string(from: NSDecimalNumber(decimal: value)) ?? AmountFormatting.plainString(value)
  }

  static func quote(_ value: Decimal, nativePrice: Decimal?, assetType: String?) -> String {
    guard value > 0 else { return "0" }
    return format(value, nativePrice: nativePrice, assetType: assetType, rounding: .down)
  }
}
