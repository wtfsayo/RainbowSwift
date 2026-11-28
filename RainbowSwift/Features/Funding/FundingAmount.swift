// Port of src/systems/funding/utils/sliderWorklets.ts
import Foundation

enum FundingDepositAmount {
  private static let posix = Locale(identifier: "en_US_POSIX")
  private static let sliderMax = 100.0

  static func applyingKey(_ key: String, to current: String, decimals: Int) -> String? {
    var text = current
    if text == "0" && key != "." && key != "delete" { text = "" }
    switch key {
    case "delete":
      if !text.isEmpty { text.removeLast() }
    case ".":
      guard decimals > 0, !text.contains(".") else { return nil }
      text = text.isEmpty ? "0." : text + "."
    default:
      guard text.count < 78 else { return nil }
      if let point = text.firstIndex(of: "."), text.distance(from: text.index(after: point), to: text.endIndex) >= decimals { return nil }
      text += key
    }
    return text.isEmpty ? "0" : text
  }
  // MARK: Slider math (utils/sliderWorklets.ts)

  static func amountFromProgress(_ progress: Double, balance: Decimal, price: Decimal, decimals: Int, nativeDecimals: Int = 2)
    -> (amount: String, native: String, trueBalance: Decimal?) {
    let clamped = min(sliderMax, max(0, progress))
    if progress == 0 || balance == 0 { return ("0", "0", nil) }
    if clamped >= sliderMax {
      let places: Int
      if balance < 1 {
        let order = Int(floor(log10(NSDecimalNumber(decimal: balance).doubleValue)))
        places = min(-order - 1 + 3, 8)
      } else {
        places = min(decimals, 3)
      }
      let display = fixed(balance, places: max(0, places), mode: .down, trimmed: true)
      let native = fixed(parse(display) * price, places: nativeDecimals, mode: .plain)
      return (display, native, balance)
    }
    let raw = balance * Decimal(clamped / sliderMax)
    let formatted = AmountFormatting.significantDecimals(raw, decimals: decimals).replacingOccurrences(of: ",", with: "")
    let native = fixed(parse(formatted) * price, places: nativeDecimals, mode: .plain)
    return (formatted, native, nil)
  }

  static func progress(amount: Decimal, balance: Decimal) -> Double {
    guard balance > 0 else { return 0 }
    let ratio = NSDecimalNumber(decimal: amount / balance).doubleValue * sliderMax
    return ratio.isFinite ? min(sliderMax, max(0, ratio)) : 0
  }

  static func parse(_ text: String) -> Decimal {
    let cleaned = text.replacingOccurrences(of: ",", with: "")
    return Decimal(string: cleaned, locale: posix) ?? 0
  }

  /// toFixedWorklet / truncateToDecimals, as a plain decimal string without trailing separator.
  static func fixed(_ value: Decimal, places: Int, mode: NSDecimalNumber.RoundingMode, trimmed: Bool = false) -> String {
    var input = value
    var output = Decimal()
    NSDecimalRound(&output, &input, places, mode)
    if trimmed { return AmountFormatting.plainString(output) }
    let text = AmountFormatting.plainString(output)
    guard places > 0 else { return text }
    let current = text.firstIndex(of: ".").map { text.distance(from: $0, to: text.endIndex) - 1 } ?? 0
    if current >= places { return text }
    return (text.contains(".") ? text : text + ".") + String(repeating: "0", count: places - current)
  }

  /// addCommasToNumber, keeping a trailing "." and typed zeros.
  static func addCommas(_ text: String) -> String {
    let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
    guard let integer = parts.first else { return text }
    var grouped = ""
    for (offset, character) in integer.reversed().enumerated() {
      if offset > 0 && offset % 3 == 0 { grouped.append(",") }
      grouped.append(character)
    }
    let head = String(grouped.reversed())
    return parts.count > 1 ? head + "." + parts[1] : head
  }
}

enum FundingWithdrawalAmount {
  private static let posix = Locale(identifier: "en_US_POSIX")
  // MARK: Slider math (utils/sliderWorklets.ts)

  /// valueFromSliderProgress(progress, balance, 2)
  static func valueFromProgress(_ progress: Double, balance: Decimal) -> (amount: String, isMax: Bool) {
    let places = 2
    let max = 100.0
    if progress == 0 || balance == 0 { return ("0", false) }
    let clamped = Swift.min(max, Swift.max(0, progress))
    if clamped >= max { return (fixed(balance, places: places), true) }
    return (fixed(balance * Decimal(clamped / max), places: places), false)
  }

  /// sliderProgressFromAmount
  static func progress(amount: String, balance: Decimal) -> Double {
    guard balance > 0 else { return 0 }
    let ratio = NSDecimalNumber(decimal: parse(amount) / balance).doubleValue * 100
    return ratio.isFinite ? Swift.min(100, Swift.max(0, ratio)) : 0
  }

  /// sanitizeAmount
  static func sanitize(_ text: String) -> String {
    let cleaned = String(text.filter { $0.isASCII && ($0.isNumber || $0 == ".") })
    return cleaned.isEmpty ? "0" : cleaned
  }

  static func parse(_ text: String) -> Decimal {
    var cleaned = text.replacingOccurrences(of: ",", with: "")
    if cleaned.hasSuffix(".") { cleaned.removeLast() }
    return Decimal(string: cleaned, locale: posix) ?? 0
  }

  static func plain(_ value: Decimal) -> String { AmountFormatting.plainString(value) }

  /// toFixedWorklet: round half up to `places`, always showing `places` decimals.
  static func fixed(_ value: Decimal, places: Int) -> String {
    FundingDepositAmount.fixed(value, places: places, mode: .plain)
  }

  /// addCommasToNumber: grouping only from 1,000, keeping a typed trailing ".".
  static func addCommas(_ text: String) -> String {
    guard parse(text) >= 1000 else { return text }
    let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
    guard let integer = parts.first else { return text }
    var grouped = ""
    for (offset, character) in integer.reversed().enumerated() {
      if offset > 0 && offset % 3 == 0 { grouped.append(",") }
      grouped.append(character)
    }
    let head = String(grouped.reversed())
    return parts.count > 1 ? head + "." + parts[1] : head
  }
}
