// Port of src/features/polymarket/utils/polymarketOrderExecution.ts
import Foundation

/// JavaScript `number` helpers, so order amounts round exactly like @polymarket/clob-client-v2 `utilities.ts`.
enum PolymarketNumber {
  /// ECMAScript Number::toString(10).
  static func jsString(_ value: Double) -> String {
    if value == 0 { return "0" }
    if value.isNaN { return "NaN" }
    if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
    if value < 0 { return "-" + jsString(-value) }

    // Swift's `description` is the shortest round-trip representation; re-layout it with JavaScript's exponent thresholds.
    let description = "\(value)"
    var mantissa = description
    var exponent = 0
    if let marker = description.firstIndex(where: { $0 == "e" || $0 == "E" }) {
      mantissa = String(description[..<marker])
      exponent = Int(description[description.index(after: marker)...]) ?? 0
    }
    let parts = mantissa.split(separator: ".", omittingEmptySubsequences: false)
    let integerPart = String(parts[0])
    let fractionPart = parts.count > 1 ? String(parts[1]) : ""
    var digits = integerPart + fractionPart
    var point = integerPart.count + exponent
    while digits.count > 1, digits.hasPrefix("0") {
      digits.removeFirst()
      point -= 1
    }
    while digits.count > 1, digits.hasSuffix("0") { digits.removeLast() }

    let count = digits.count
    if count <= point, point <= 21 { return digits + String(repeating: "0", count: point - count) }
    if 0 < point, point <= 21 {
      let split = digits.index(digits.startIndex, offsetBy: point)
      return String(digits[..<split]) + "." + String(digits[split...])
    }
    if -6 < point, point <= 0 { return "0." + String(repeating: "0", count: -point) + digits }

    let scientific = point - 1
    let sign = scientific < 0 ? "-" : "+"
    let head = String(digits.prefix(1))
    let tail = String(digits.dropFirst())
    return head + (tail.isEmpty ? "" : "." + tail) + "e" + sign + String(abs(scientific))
  }

  /// utilities.ts decimalPlaces.
  static func decimalPlaces(_ value: Double) -> Int {
    if value.rounded(.towardZero) == value { return 0 }
    let parts = jsString(value).split(separator: ".", omittingEmptySubsequences: false)
    return parts.count <= 1 ? 0 : parts[1].count
  }

  private static func scale(_ decimals: Int) -> Double { pow(10, Double(decimals)) }

  static func roundDown(_ value: Double, _ decimals: Int) -> Double {
    if decimalPlaces(value) <= decimals { return value }
    return (value * scale(decimals)).rounded(.down) / scale(decimals)
  }

  static func roundUp(_ value: Double, _ decimals: Int) -> Double {
    if decimalPlaces(value) <= decimals { return value }
    return (value * scale(decimals)).rounded(.up) / scale(decimals)
  }

  /// `Math.round((num + Number.EPSILON) * 10 ** decimals) / 10 ** decimals`.
  static func roundNormal(_ value: Double, _ decimals: Int) -> Double {
    if decimalPlaces(value) <= decimals { return value }
    return ((value + Double.ulpOfOne) * scale(decimals) + 0.5).rounded(.down) / scale(decimals)
  }

  /// viem `parseUnits(value, 6).toString()` for a plain decimal string.
  static func parseUnits(_ text: String, decimals: Int) throws -> String {
    guard !text.isEmpty, text.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }) else {
      throw PolymarketError.invalidInput("Invalid amount \(text)")
    }
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count <= 2 else { throw PolymarketError.invalidInput("Invalid amount \(text)") }
    var integer = String(parts[0])
    var fraction = parts.count > 1 ? String(parts[1]) : ""

    if fraction.count > decimals {
      // viem rounds half up on the first dropped digit.
      let roundUp = (fraction[fraction.index(fraction.startIndex, offsetBy: decimals)].wholeNumberValue ?? 0) >= 5
      fraction = String(fraction.prefix(decimals))
      if roundUp {
        var carried = Array(integer + fraction)
        var index = carried.count - 1
        while index >= 0 {
          if carried[index] == "9" {
            carried[index] = "0"
            index -= 1
          } else {
            carried[index] = Character(String((carried[index].wholeNumberValue ?? 0) + 1))
            break
          }
        }
        let joined = (index < 0 ? "1" : "") + String(carried)
        integer = String(joined.dropLast(decimals))
        fraction = String(joined.suffix(decimals))
      }
    } else {
      fraction += String(repeating: "0", count: decimals - fraction.count)
    }

    let combined = (integer + fraction).drop { $0 == "0" }
    return combined.isEmpty ? "0" : String(combined)
  }

  static func decimal(_ text: String?) -> Decimal? {
    guard let text, !text.isEmpty else { return nil }
    return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
  }

  static func string(_ value: Decimal) -> String {
    NSDecimalNumber(decimal: value).stringValue
  }

  static func double(_ value: Decimal) -> Double { NSDecimalNumber(decimal: value).doubleValue }
}
