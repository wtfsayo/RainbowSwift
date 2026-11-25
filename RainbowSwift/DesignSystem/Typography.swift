import SwiftUI

// MARK: - Type scale (ported from rainbow/src/design-system/typography/typeHierarchy.ts)
// Registered font files use PostScript names: SFRounded-<Weight>.

enum RainbowWeight: String, CaseIterable {
  case regular = "SFRounded-Regular"
  case medium = "SFRounded-Medium"
  case semibold = "SFRounded-Semibold"
  case bold = "SFRounded-Bold"
  case heavy = "SFRounded-Heavy"
  case black = "SFRounded-Black"
}

struct RainbowType {
  let size: CGFloat
  let lineHeight: CGFloat
  let tracking: CGFloat
  let weight: RainbowWeight

  var font: Font { .custom(weight.rawValue, size: size) }
}

/// Rainbow type presets (size / lineHeight / letterSpacing straight from typeHierarchy.ts).
extension RainbowType {
  // headings
  static let balance = RainbowType(size: 44, lineHeight: 52, tracking: 0.37, weight: .heavy)
  static let heading76 = RainbowType(size: 76, lineHeight: 91, tracking: 0.37, weight: .heavy)
  static let heading64 = RainbowType(size: 64, lineHeight: 76, tracking: 0.37, weight: .heavy)
  static let heading54 = RainbowType(size: 54, lineHeight: 64, tracking: 0.37, weight: .heavy)
  static let heading44 = RainbowType(size: 44, lineHeight: 52, tracking: 0.37, weight: .bold)
  static let heading34 = RainbowType(size: 34, lineHeight: 41, tracking: 0.38, weight: .bold)
  static let heading30 = RainbowType(size: 30, lineHeight: 37, tracking: 0.37, weight: .bold)
  static let heading26 = RainbowType(size: 26, lineHeight: 32, tracking: 0.36, weight: .bold)
  static let heading22 = RainbowType(size: 22, lineHeight: 28, tracking: 0.34, weight: .bold)
  // text
  static let title20 = RainbowType(size: 20, lineHeight: 24, tracking: 0.36, weight: .bold)
  static let body17 = RainbowType(size: 17, lineHeight: 22, tracking: 0.37, weight: .medium)
  static let body17Semibold = RainbowType(size: 17, lineHeight: 22, tracking: 0.37, weight: .semibold)
  static let sub15 = RainbowType(size: 15, lineHeight: 20, tracking: 0.44, weight: .medium)
  static let sub15Semibold = RainbowType(size: 15, lineHeight: 20, tracking: 0.44, weight: .semibold)
  static let caption13 = RainbowType(size: 13, lineHeight: 18, tracking: 0.51, weight: .medium)
  static let caption13Semibold = RainbowType(size: 13, lineHeight: 18, tracking: 0.51, weight: .semibold)
  static let caption14 = RainbowType(size: 14, lineHeight: 19, tracking: 0.44, weight: .medium)
  static let mini11 = RainbowType(size: 11, lineHeight: 14, tracking: 0.56, weight: .semibold)
  static let tiny10 = RainbowType(size: 10, lineHeight: 12, tracking: 0.56, weight: .semibold)
  // deprecated sizes still used by legacy components
  static let deprecated16 = RainbowType(size: 16, lineHeight: 22, tracking: 0.6, weight: .semibold) // '16px / 22px (Deprecated)'
  static let deprecated14 = RainbowType(size: 14, lineHeight: 19, tracking: 0.6, weight: .bold)     // '14px / 19px (Deprecated)'
  // monospace (amounts / addresses)
  static let mono17 = RainbowType(size: 17, lineHeight: 22, tracking: 0.37, weight: .medium)
  static let mono22 = RainbowType(size: 22, lineHeight: 28, tracking: 0.34, weight: .bold)
}

/// Preset namespace alias — `RT.body17` keeps working alongside `.body17`.
typealias RT = RainbowType

// MARK: - Text styling

extension Text {
  /// Applies Rainbow type font + tracking. Call once per Text.
  func rainbow(_ type: RainbowType) -> Text {
    font(type.font)
      .tracking(type.tracking)
  }
}

extension View {
  /// Rainbow line-height; apply on containers where leading matters.
  func rainbowLineHeight(_ type: RainbowType) -> some View {
    lineSpacing(type.lineHeight - type.size)
  }
}
// MARK: - Number formatting

enum Format {
  static let currency: NumberFormatter = {
    let f = NumberFormatter()
    f.numberStyle = .currency
    f.currencyCode = "USD"
    f.maximumFractionDigits = 2
    f.minimumFractionDigits = 2
    return f
  }()

  static func usd(_ value: Double, compact: Bool = false) -> String {
    if compact, abs(value) >= 1000 {
      let f = NumberFormatter()
      f.numberStyle = .currency
      f.currencyCode = "USD"
      f.maximumFractionDigits = 0
      return f.string(from: NSNumber(value: value)) ?? "$0"
    }
    return currency.string(from: NSNumber(value: value)) ?? "$0.00"
  }

  static func token(_ value: Double, symbol: String) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.maximumFractionDigits = min(6, max(2, Int(-log10(abs(value) + 1e-12)) + 4))
    f.minimumFractionDigits = 2
    let s = f.string(from: NSNumber(value: value)) ?? "0"
    return "\(s) \(symbol)"
  }

  static func percent(_ value: Double) -> String {
    let sign = value >= 0 ? "+" : ""
    return String(format: "%@%.2f%%", sign, value)
  }

  static func address(_ a: String) -> String {
    guard a.count > 12 else { return a }
    return "\(a.prefix(6))…\(a.suffix(4))"
  }
}
