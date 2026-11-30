import SwiftUI

extension RColor.Polymarket {
  /// polymarket/constants.ts CATEGORIES.
  static let categories: [RColor.ThemedColor] = [
    .init(0xE445D3, 0xC863E8), .init(0x1DB847, 0x61D36E),
    .init(0xF8A24B, 0xF8A24B), .init(0x4F60FF, 0x4F60FF),
    .init(0x8943F8, 0xAA75FF), .init(0xD39013, 0xEEA929),
    .init(0x92BF16, 0xBAE447), .init(0x438DFB, 0x438DFB),
    .init(0xF54F4F, 0xF54F4F), .init(0x6BBDFF, 0x6BBDFF),
    .init(0x43D4C8, 0x43D4C8), .init(0x479DE4, 0x479DE4),
    .init(0xF54F4F, 0xF262E3),
  ]
  static let navigatorAccent = categories[0].resolve(dark: true)
  // PolymarketTabSelector.tsx:153-155 selected tab highlight.
  static let navigatorSelectionDark = Color(hex: 0x82408F).opacity(0.3)
  static let navigatorSelectionLight = Color(hex: 0xFF76FF).opacity(0.07)
  static let navigatorSelectionBorder = Color(hex: 0xDC91F4).opacity(0.06)
  static let navigatorBalanceDark = Color(hex: 0x1C0D20)
  static let marketSheetColors = [Color(hex: 0x8BCAF2), Color(hex: 0xDC5CEA), Color(hex: 0x3666F4)]
  static let outcomeRedDark = Color(hex: 0xFF655A)
  static let overGreen = Color(hex: 0x3ECF5B)
  static let redeemBackgroundDark = Color(hex: 0x191919)
  static let positionGradient = Color(hex: 0xF0F2F5)
  static let marketButtonDark = Color(hex: 0xF5F8FF).opacity(0.06)
  static let p3Black = Color(hex: 0x000000)
  static let p3WhiteHalf = Color(hex: 0xFFFFFF).opacity(0.5)
  static let p3WhiteBorder = Color(hex: 0xFFFFFF).opacity(0.08)
  static let p3WhiteCard = Color(hex: 0xFFFFFF).opacity(0.9)
  static let white02 = Color.white.opacity(0.02)
  static let white03 = Color.white.opacity(0.03)
  static let white04 = Color.white.opacity(0.04)
  static let white05 = Color.white.opacity(0.05)
  static let white06 = Color.white.opacity(0.06)
  static let white07 = Color.white.opacity(0.07)
  static let white08 = Color.white.opacity(0.08)
  static let white10 = Color.white.opacity(0.1)
  static let white12 = Color.white.opacity(0.12)
  static let white15 = Color.white.opacity(0.15)
  static let white16 = Color.white.opacity(0.16)
  static let white18 = Color.white.opacity(0.18)
  static let white22 = Color.white.opacity(0.22)
  static let white28 = Color.white.opacity(0.28)
  static let white30 = Color.white.opacity(0.3)
  static let white50 = Color.white.opacity(0.5)
  static let white54 = Color.white.opacity(0.54)
  static let white80 = Color.white.opacity(0.8)
  static let white81 = Color.white.opacity(0.81)
  static let white89 = Color.white.opacity(0.89)
  static let white90 = Color.white.opacity(0.9)
  static let black00 = Color.black.opacity(0)
  static let black02 = Color.black.opacity(0.02)
  static let black04 = Color.black.opacity(0.04)
  static let black30 = Color.black.opacity(0.3)
  static let black03 = Color.black.opacity(0.03)
  static let black05 = Color.black.opacity(0.05)
  static let black06 = Color.black.opacity(0.06)
  static let black12 = Color.black.opacity(0.12)
  /// getImageColors.ts fallback for monochrome image colors.
  static let imageFallbackHex = "#525b66"
  /// getMarketColor.ts DRAW_COLOR and foregroundColors green/red.
  static let draw = RColor.ThemedColor(0x808080, 0x808080)
  static let outcomeGreen = RColor.ThemedColor(0x1DB847, 0x4BD166)
  static let outcomeThemeRed = RColor.ThemedColor(0xFA423C, 0xFF584D)
}

