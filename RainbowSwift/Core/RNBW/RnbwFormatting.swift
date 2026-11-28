import Foundation

enum RnbwFormatting {
  static func amount(_ amount: Decimal, decimals: Int = 1, small: String = "< 0.01") -> String {
    guard amount != 0 else { return "0" }
    var value = amount
    var truncated = Decimal()
    NSDecimalRound(&truncated, &value, decimals, .down)
    guard truncated >= Decimal(string: "0.01")! else { return small }
    return AmountFormatting.grouped(truncated, fractionDigits: AmountFormatting.decimalPlaces(truncated))
  }
}
