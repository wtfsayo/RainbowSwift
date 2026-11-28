// Port of src/features/polymarket/utils/getOutcomeTeam.ts
// Polymarket accent colors (getOutcomeTeam, getOutcomeTeamColor), plus:
//   src/features/polymarket/utils/getMarketColor.ts   (getMarketColors, getOutcomeColors, getPositionColors)
//   src/features/polymarket/utils/getColorBySeed.ts   (getColorBySeed)
//   src/features/polymarket/utils/sports.ts           (isDrawMarket)
//   src/features/polymarket/utils/marketClassification.ts (isTeamBasedOutcome)
//   src/design-system/color/getHighContrastColor.ts   (getHighContrastColor, on chroma-js 2.1.0)
//   src/worklets/colors.ts                            (oklchToHex, projectToGamut)
//
// Colors are `ResponseByTheme<string>` in RN. Here `PolymarketThemeColor` carries the light and dark variants and
// resolves to a Color / RAccentColor for either mode.
import Foundation
import SwiftUI
import WalletCore

// MARK: - Theme color value

/// An 8-bit RGBA color, the value behind one side of RN's `ResponseByTheme<string>`.
struct PolymarketRGBA: Equatable, Sendable {
  let red: Int
  let green: Int
  let blue: Int
  let alpha: Double

  /// Display P3 components, like every other color the port builds from RN component values.
  var color: Color { Color(rnRed: Double(red), green: Double(green), blue: Double(blue), opacity: alpha) }
  var hex: String { String(format: "#%02x%02x%02x", red, green, blue) }

  init(red: Int, green: Int, blue: Int, alpha: Double = 1) {
    self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
  }

  init(hex: UInt32) {
    self.init(red: Int((hex >> 16) & 0xFF), green: Int((hex >> 8) & 0xFF), blue: Int(hex & 0xFF))
  }
}

/// `ResponseByTheme<string>`: the light-mode and dark-mode variants of one accent color.
struct PolymarketThemeColor: Equatable, Sendable {
  let light: PolymarketRGBA
  let dark: PolymarketRGBA

  init(light: PolymarketRGBA, dark: PolymarketRGBA) {
    self.light = light
    self.dark = dark
  }

  init(_ token: RColor.ThemedColor) {
    let light = PolymarketRGBA(hex: token.light)
    let dark = PolymarketRGBA(hex: token.dark)
    self.light = PolymarketRGBA(red: light.red, green: light.green, blue: light.blue, alpha: Double(token.lightAlpha))
    self.dark = PolymarketRGBA(red: dark.red, green: dark.green, blue: dark.blue, alpha: Double(token.darkAlpha))
  }

  /// RN `getColorValueForThemeWorklet(colors, isDarkMode)` / `colors[isDarkMode ? 'dark' : 'light']`.
  func rgba(isDark: Bool) -> PolymarketRGBA { isDark ? dark : light }
  func color(isDark: Bool) -> Color { rgba(isDark: isDark).color }
  func color(for mode: RColorMode) -> Color { color(isDark: mode.isDark) }
  /// The accent the rest of the port feeds to `.rainbowAccentColor`.
  func accent(isDark: Bool) -> RAccentColor { RAccentColor(color(isDark: isDark)) }
  func accent(for mode: RColorMode) -> RAccentColor { accent(isDark: mode.isDark) }

  static func uniform(_ color: PolymarketRGBA) -> PolymarketThemeColor { PolymarketThemeColor(light: color, dark: color) }

}

// MARK: - Outcome / market accents

enum PolymarketTeamColors {
  // MARK: Team resolution (getOutcomeTeam.ts)

  /// getOutcomeTeam: match by alias, name, then abbreviation (case-insensitive, first team that matches any wins),
  /// otherwise fall back to the team at the outcome's index (some outcomes use a nickname that matches none of them).
  static func team(outcome: String, outcomeIndex: Int, teams: [PolymarketTeam]?) -> PolymarketTeam? {
    guard let teams else { return nil }
    let outcomeLowerCase = outcome.lowercased()
    if let team = teams.first(where: { team in
      team.alias?.lowercased() == outcomeLowerCase
        || team.name.lowercased() == outcomeLowerCase
        || team.abbreviation?.lowercased() == outcomeLowerCase
    }) { return team }
    return teams.indices.contains(outcomeIndex) ? teams[outcomeIndex] : nil
  }

  /// getOutcomeTeamColor: the matched team's color, else a color seeded by the outcome label.
  static func teamColor(outcome: String, outcomeIndex: Int, teams: [PolymarketTeam]?) -> PolymarketThemeColor {
    team(outcome: outcome, outcomeIndex: outcomeIndex, teams: teams)?.color ?? colorBySeed(outcome)
  }

  // MARK: Classification

  /// marketClassification.ts isTeamBasedOutcome: anything that is not Yes/No or Over/Under.
  static func isTeamBasedOutcome(_ outcome: String) -> Bool {
    switch outcome.lowercased() {
    case "yes", "no", "over", "under": false
    default: true
    }
  }

  /// sports.ts isDrawMarket.
  static func isDrawMarket(_ market: PolymarketMarket) -> Bool {
    (market.slug ?? "").contains("-draw") || market.question.lowercased().contains("draw")
  }

  // MARK: Outcome colors (getMarketColor.ts)

  /// getOutcomeColors. Without `teams`, outcome 0 is green and every other outcome red; with `teams`, a draw market is
  /// grey and every other outcome takes its team's color.
  static func outcomeColors(market: PolymarketMarket, outcome: String, outcomeIndex: Int, teams: [PolymarketTeam]?) -> PolymarketThemeColor {
    guard let teams else { return PolymarketThemeColor(outcomeIndex == 0 ? RColor.Polymarket.outcomeGreen : RColor.Polymarket.outcomeThemeRed) }
    return isDrawMarket(market) ? PolymarketThemeColor(RColor.Polymarket.draw) : teamColor(outcome: outcome, outcomeIndex: outcomeIndex, teams: teams)
  }

  /// The selected-outcome accent for one outcome of a market, the way SingleMarketEvent.tsx derives it: the outcome
  /// label is `market.outcomes[outcomeIndex]` (the group title for a grouped market that has no such outcome), and
  /// `teams` only applies to team-based outcomes, so Yes/No and Over/Under keep the green/red pair.
  static func selectedOutcomeColors(market: PolymarketMarket, outcomeIndex: Int, teams: [PolymarketTeam]?) -> PolymarketThemeColor {
    let outcomes = market.outcomeNames
    let outcome = outcomes.indices.contains(outcomeIndex) ? outcomes[outcomeIndex] : (market.groupItemTitle ?? market.question)
    return outcomeColors(market: market, outcome: outcome, outcomeIndex: outcomeIndex, teams: isTeamBasedOutcome(outcome) ? teams : nil)
  }

  /// getPositionColors: a team-based position with teams uses its team color, anything else the market's color.
  static func positionColors(outcome: String, outcomeIndex: Int, teams: [PolymarketTeam]?, marketColor: PolymarketThemeColor) -> PolymarketThemeColor {
    if isTeamBasedOutcome(outcome), let teams {
      return teamColor(outcome: outcome, outcomeIndex: outcomeIndex, teams: teams)
    }
    return marketColor
  }

  /// getMarketColors: the series color's primary/secondary accents, else the event color for a single-market event,
  /// else a color seeded by the market's condition id.
  static func marketColors(market: PolymarketMarket, eventColor: PolymarketThemeColor) -> (color: PolymarketThemeColor, secondaryColor: PolymarketThemeColor?) {
    let parts = market.seriesColor?.split(separator: ",", omittingEmptySubsequences: false).map(String.init) ?? []
    let primary = parts.first
    let secondary = parts.count > 1 ? parts[1] : nil
    let isSingleMarketEvent = market.negRisk == false && market.groupItemTitle == ""
    return (
      highContrastColor(primary) ?? (isSingleMarketEvent ? eventColor : colorBySeed(market.conditionId ?? "")),
      highContrastColor(secondary)
    )
  }

  // MARK: Seeded color (getColorBySeed.ts)

  private static let twoPi = Double.pi * 2
  private static let uint32Max = 4_294_967_295.0
  private static let chromaRange = (min: 0.11, max: 0.21)
  private static let lightnessRange = (min: 0.56, max: 0.68)

  /// getColorBySeed: a stable OkLCH color for any string, contrast-adjusted per theme.
  static func colorBySeed(_ seed: String) -> PolymarketThemeColor {
    let hex = colorFromSeed(seed)
    if let adjusted = highContrastColor(hex) { return adjusted }
    // oklchToHex always yields a valid #rrggbb, so the grey fallback is unreachable.
    guard let parsed = parseHex(hex) else { return PolymarketThemeColor(RColor.Polymarket.draw) }
    return .uniform(parsed.rgba)
  }

  private static func colorFromSeed(_ seed: String) -> String {
    let normalizedSeed = seed.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    // viem isHex (strict): /^0x[0-9a-fA-F]*$/
    let isHex = normalizedSeed.hasPrefix("0x") && normalizedSeed.dropFirst(2).allSatisfy { $0.isASCII && $0.isHexDigit }
    let normalizedHex = isHex ? normalizedSeed : "0x" + Hash.keccak256(data: Data(normalizedSeed.utf8)).map { String(format: "%02x", $0) }.joined()
    var seedHex = normalizedHex
    if let range = seedHex.range(of: "0x") { seedHex.removeSubrange(range) }
    if seedHex.count < 64 { seedHex = String(repeating: "0", count: 64 - seedHex.count) + seedHex }
    let length = seedHex.count

    let hueSeed = seedChannelValue(seedHex, start: length - 8)
    let chromaSeed = seedChannelValue(seedHex, start: length - 16)
    let lightnessSeed = seedChannelValue(seedHex, start: length - 24)

    let h = hueSeed * twoPi
    let c = chromaRange.min + chromaSeed * (chromaRange.max - chromaRange.min)
    let l = lightnessRange.min + lightnessSeed * (lightnessRange.max - lightnessRange.min)
    return oklchToHex(l: l, c: c, h: h)
  }

  private static func seedChannelValue(_ hex: String, start: Int) -> Double {
    let digits = Array(hex.utf8)
    let end = min(start + 8, digits.count)
    var channel = start < end ? String(decoding: digits[start..<end], as: UTF8.self) : ""
    if channel.count < 8 { channel += String(repeating: "0", count: 8 - channel.count) }
    guard let value = UInt64(channel, radix: 16) else { return 0 }
    return Double(value) / uint32Max
  }

  // MARK: OkLCH (worklets/colors.ts)

  private static func clampUnit(_ value: Double) -> Double { max(0, min(1, value)) }

  private static func linearToGamma(_ value: Double) -> Double {
    value <= 0.0031308 ? 12.92 * value : 1.055 * pow(value, 1 / 2.4) - 0.055
  }

  /// oklabToRgb: channels are clamped to 0...1, exactly as RN does.
  private static func oklabToRgb(l: Double, a: Double, b: Double) -> (r: Double, g: Double, b: Double) {
    let clampedL = clampUnit(l)
    let lCbrt = clampedL + 0.3963377774 * a + 0.2158037573 * b
    let mCbrt = clampedL - 0.1055613458 * a - 0.0638541728 * b
    let sCbrt = clampedL - 0.0894841775 * a - 1.291485548 * b
    let l3 = lCbrt * lCbrt * lCbrt
    let m3 = mCbrt * mCbrt * mCbrt
    let s3 = sCbrt * sCbrt * sCbrt
    let lr = +4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3
    let lg = -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3
    let lb = -0.0041960863 * l3 - 0.7034186147 * m3 + 1.707614701 * s3
    return (clampUnit(linearToGamma(lr)), clampUnit(linearToGamma(lg)), clampUnit(linearToGamma(lb)))
  }

  private static func isInGamut(_ rgb: (r: Double, g: Double, b: Double)) -> Bool {
    rgb.r >= 0 && rgb.r <= 1 && rgb.g >= 0 && rgb.g <= 1 && rgb.b >= 0 && rgb.b <= 1
  }

  private static func findMaxChroma(l: Double, c: Double, h: Double, precision: Double = 0.001) -> Double {
    var lo = 0.0
    var hi = c
    while hi - lo > precision {
      let mid = (lo + hi) / 2
      let rgb = oklabToRgb(l: l, a: mid * cos(h), b: mid * sin(h))
      if isInGamut(rgb) { lo = mid } else { hi = mid }
    }
    return lo
  }

  private static func projectToGamut(l: Double, c: Double, h: Double, maxAttempts: Int = 5, precision: Double = 0.001) -> (l: Double, c: Double, h: Double) {
    var lightness = l
    var attempts = 0
    while attempts < maxAttempts {
      // RN searches with the original lightness on every attempt and only reports the adjusted one.
      let projected = findMaxChroma(l: l, c: c, h: h, precision: precision)
      if projected >= 0.02 { return (lightness, projected, h) }
      lightness = lightness < 0.5 ? min(0.9, lightness + 0.1) : max(0.1, lightness - 0.1)
      attempts += 1
    }
    return (0.5, 0.01, h)
  }

  private static func oklchToHex(l: Double, c: Double, h: Double) -> String {
    let safe = projectToGamut(l: l, c: c, h: h)
    let rgb = oklabToRgb(l: safe.l, a: safe.c * cos(safe.h), b: safe.c * sin(safe.h))
    func channel(_ value: Double) -> String { String(format: "%02x", Int((value * 255).rounded())) }
    return "#" + channel(rgb.r) + channel(rgb.g) + channel(rgb.b)
  }

  // MARK: High-contrast accents (getHighContrastColor.ts)

  private static let lightContrastTarget = 2.125
  private static let darkContrastTarget = 3.0
  /// DARK_LUMINANCE_TARGET = 3 * (luminance(blueGrey100) + 0.05) - 0.05, blueGrey100 = #242529.
  private static let darkLuminanceTarget = darkContrastTarget * (ChromaColor(r: 0x24, g: 0x25, b: 0x29).luminance + 0.05) - 0.05
  private static let darkLightnessTarget = 116 * cbrt(darkLuminanceTarget) - 16

  /// getHighContrastColor(color): light/dark accents adjusted for contrast against their backgrounds, or nil when the
  /// string is not a color. Only hex strings are parsed; the Gamma API never sends another format.
  static func highContrastColor(_ input: String?) -> PolymarketThemeColor? {
    guard let parsed = parseHex(input ?? "") else { return nil }
    let luminance = parsed.luminance
    let lightContrast = 1.05 / (luminance + 0.05)

    var light = parsed.rgba
    var dark = parsed.rgba

    if lightContrast < lightContrastTarget {
      let lch = parsed.lch
      let reduction = min(28, max(0, (lightContrastTarget - lightContrast) * (lch.c < 8 ? 32 : 24)))
      light = ChromaColor.fromLch(l: lch.l - reduction, c: lch.c, h: lch.h).rgba
    }

    if luminance < darkLuminanceTarget {
      let alpha = parsed.a
      let lab = parsed.lab
      var adjusted = ChromaColor.fromLab(l: darkLightnessTarget, a: lab.a, b: lab.b, alpha: alpha)
      if adjusted.clipped {
        var lower = 0.0
        var upper = 1.0
        for _ in 0..<8 {
          let chromaScale = (lower + upper) / 2
          let candidate = ChromaColor.fromLab(l: darkLightnessTarget, a: lab.a * chromaScale, b: lab.b * chromaScale, alpha: alpha)
          if candidate.clipped {
            upper = chromaScale
          } else {
            lower = chromaScale
            adjusted = candidate
          }
        }
      }
      dark = adjusted.hexRoundTripRgba
    }
    return PolymarketThemeColor(light: light, dark: dark)
  }

  /// chroma(hex): `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, with or without the `#`.
  private static func parseHex(_ input: String) -> ChromaColor? {
    var digits = Substring(input)
    if digits.hasPrefix("#") { digits = digits.dropFirst() }
    guard [3, 4, 6, 8].contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
    var expanded = String(digits)
    if digits.count <= 4 { expanded = digits.map { "\($0)\($0)" }.joined() }
    guard let value = UInt64(expanded, radix: 16) else { return nil }
    if expanded.count == 6 {
      return ChromaColor(r: Double((value >> 16) & 0xFF), g: Double((value >> 8) & 0xFF), b: Double(value & 0xFF))
    }
    let alpha = (Double(value & 0xFF) / 255 * 100).rounded() / 100
    return ChromaColor(r: Double((value >> 24) & 0xFF), g: Double((value >> 16) & 0xFF), b: Double((value >> 8) & 0xFF), a: alpha)
  }
}

// MARK: - chroma-js 2.1.0

/// The slice of chroma-js 2.1.0 getHighContrastColor uses: sRGB channels clamped to 0...255 with a `clipped` flag,
/// luminance, Lab/LCH conversion (D65, Kn = 18) and Lab/LCH construction.
private struct ChromaColor {
  let r: Double
  let g: Double
  let b: Double
  let a: Double
  let clipped: Bool

  private static let xn = 0.950470
  private static let yn = 1.0
  private static let zn = 1.088830
  private static let t0 = 0.137931034
  private static let t1 = 0.206896552
  private static let t2 = 0.12841855
  private static let t3 = 0.008856452

  /// utils.limit: passes NaN through like JS.
  private static func limit(_ x: Double, _ lo: Double, _ hi: Double) -> Double { x < lo ? lo : x > hi ? hi : x }

  init(r: Double, g: Double, b: Double, a: Double = 1) {
    clipped = r < 0 || r > 255 || g < 0 || g > 255 || b < 0 || b > 255
    self.r = Self.limit(r, 0, 255)
    self.g = Self.limit(g, 0, 255)
    self.b = Self.limit(b, 0, 255)
    self.a = Self.limit(a, 0, 1)
  }

  /// `color.hex()`/`color.css()` round each channel; unmodified inputs are already whole numbers.
  var rgba: PolymarketRGBA {
    PolymarketRGBA(red: Int(r.rounded()), green: Int(g.rounded()), blue: Int(b.rounded()), alpha: a)
  }

  /// `adjusted.hex()` with the default `auto` mode writes `#rrggbbaa` when alpha < 1; RN then re-parses that hex, which
  /// quantizes alpha to 1/255 and then to two decimals.
  var hexRoundTripRgba: PolymarketRGBA {
    let base = rgba
    guard a < 1 else { return PolymarketRGBA(red: base.red, green: base.green, blue: base.blue) }
    let alpha = ((a * 255).rounded() / 255 * 100).rounded() / 100
    return PolymarketRGBA(red: base.red, green: base.green, blue: base.blue, alpha: alpha)
  }

  var luminance: Double {
    func channel(_ x: Double) -> Double {
      let n = x / 255
      return n <= 0.03928 ? n / 12.92 : pow((n + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
  }

  private static func rgbXyz(_ value: Double) -> Double {
    let n = value / 255
    return n <= 0.04045 ? n / 12.92 : pow((n + 0.055) / 1.055, 2.4)
  }

  private static func xyzLab(_ t: Double) -> Double { t > t3 ? pow(t, 1.0 / 3.0) : t / t2 + t0 }
  private static func labXyz(_ t: Double) -> Double { t > t1 ? t * t * t : t2 * (t - t0) }
  private static func xyzRgb(_ value: Double) -> Double { 255 * (value <= 0.00304 ? 12.92 * value : 1.055 * pow(value, 1.0 / 2.4) - 0.055) }

  var lab: (l: Double, a: Double, b: Double) {
    let rr = Self.rgbXyz(r), gg = Self.rgbXyz(g), bb = Self.rgbXyz(b)
    let x = Self.xyzLab((0.4124564 * rr + 0.3575761 * gg + 0.1804375 * bb) / Self.xn)
    let y = Self.xyzLab((0.2126729 * rr + 0.7151522 * gg + 0.0721750 * bb) / Self.yn)
    let z = Self.xyzLab((0.0193339 * rr + 0.1191920 * gg + 0.9503041 * bb) / Self.zn)
    let l = 116 * y - 16
    return (l < 0 ? 0 : l, 500 * (x - y), 200 * (y - z))
  }

  /// lab2lch: hue is NaN for (near) achromatic colors.
  var lch: (l: Double, c: Double, h: Double) {
    let lab = self.lab
    let c = (lab.a * lab.a + lab.b * lab.b).squareRoot()
    var h = (atan2(lab.b, lab.a) * (180 / Double.pi) + 360).truncatingRemainder(dividingBy: 360)
    if (c * 10000).rounded() == 0 { h = .nan }
    return (lab.l, c, h)
  }

  /// chroma.lab(l, a, b, alpha): lab2rgb is not clamped, the Color constructor clamps and records `clipped`.
  static func fromLab(l: Double, a: Double, b: Double, alpha: Double = 1) -> ChromaColor {
    var y = (l + 16) / 116
    var x = a.isNaN ? y : y + a / 500
    var z = b.isNaN ? y : y - b / 200
    y = yn * labXyz(y)
    x = xn * labXyz(x)
    z = zn * labXyz(z)
    return ChromaColor(
      r: xyzRgb(3.2404542 * x - 1.5371385 * y - 0.4985314 * z),
      g: xyzRgb(-0.9692660 * x + 1.8760108 * y + 0.0415560 * z),
      b: xyzRgb(0.0556434 * x - 0.2040259 * y + 1.0572252 * z),
      a: alpha
    )
  }

  /// chroma.lch(l, c, h): a NaN hue is treated as 0.
  static func fromLch(l: Double, c: Double, h: Double) -> ChromaColor {
    let hue = (h.isNaN ? 0 : h) * (Double.pi / 180)
    return fromLab(l: l, a: cos(hue) * c, b: sin(hue) * c)
  }
}
