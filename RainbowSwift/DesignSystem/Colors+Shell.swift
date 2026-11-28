import SwiftUI

extension RColor {
  /// Fixed shell colors; preserve each original SwiftUI color space.
  static let shellDarkSurface = Values.surfacePrimary.resolve(dark: true)
  static let shellBrowserSurface = Color(hex: 0xF7F7F9)
  static let shellRequestLightSurface = Color(hex: 0xFBFCFD)
  static let shellEnsAccent = Color(hex: 0x735CFF)
  static let shellScannerGreen = Color(hex: 0x00E0A9)
  static let shellRainbowOrange = Color(hex: 0xFFB114)
  static let shellRainbowPink = Color(hex: 0xFF54BB)
  static let shellRainbowCyan = Color(hex: 0x00F0FF)
  static let shellShadowGrey = Color(hex: 0x25292E)
  static let shellPaleBorder = Values.separatorSecondary.resolve(dark: true)
  static let shellTabOutlineDark = Values.labelTertiary.resolve(dark: true)
  static let shellRequestBorder = Color(hex: 0x09111F).opacity(0.025)
  static let shellTabOutlineLight = Values.labelTertiary.resolve(dark: false)
  static let shellTabGlassDarkTop = Color(rnRed: 57, green: 58, blue: 64, opacity: 0.36)
  static let shellTabGlassDarkBottom = Color(rnRed: 57, green: 58, blue: 64, opacity: 0.32)
  static let shellToastGlassDarkTop = Color(red: 57 / 255, green: 58 / 255, blue: 64 / 255).opacity(0.36)
  static let shellToastGlassDarkBottom = Color(red: 57 / 255, green: 58 / 255, blue: 64 / 255).opacity(0.32)
  static let shellTabTransparentInnerDark = Color(hex: 0x1F2020)
  static let shellTabInnerLight = Color(hex: 0xFEFEFE)
  static let shellTabInnerDark = Color(hex: 0x171819)
  static let shellRequestExpandedDark = Color(hex: 0x242527)
  static let shellRequestCollapsedDark = Color(hex: 0x1F2023)
  static let shellRequestCollapsedLight = Color(hex: 0xF5F7F8)
  static let shellControlDividerDark = Color(hex: 0xF5F8FF).opacity(0.02)
  static let shellControlDividerLight = Color(hex: 0x09111F).opacity(0.015)
  static let shellBlack = Color.black
  static let shellWhite = Color.white
  static let shellBlackAlpha0_01 = Color.black.opacity(0.01)
  static let shellBlackAlpha0_02 = Color.black.opacity(0.02)
  static let shellBlackAlpha0_08 = Color.black.opacity(0.08)
  static let shellBlackAlpha0_15 = Color.black.opacity(0.15)
  static let shellBlackAlpha0_2 = Color.black.opacity(0.2)
  static let shellBlackAlpha0_28 = Color.black.opacity(0.28)
  static let shellBlackAlpha0_3 = Color.black.opacity(0.3)
  static let shellBlackAlpha0_35 = Color.black.opacity(0.35)
  static let shellBlackAlpha0_4 = Color.black.opacity(0.4)
  static let shellBlackAlpha0_44 = Color.black.opacity(0.44)
  static let shellBlackAlpha0_6 = Color.black.opacity(0.6)
  static let shellBlackAlpha0_7 = Color.black.opacity(0.7)
  static let shellBlackAlpha0_8 = Color.black.opacity(0.8)
  static let shellBlackAlpha0_85 = Color.black.opacity(0.85)
  static let shellBlackAlpha0_9 = Color.black.opacity(0.9)
  static let shellWhiteAlpha0 = Color.white.opacity(0)
  static let shellWhiteAlpha0_02 = Color.white.opacity(0.02)
  static let shellWhiteAlpha0_024 = Color.white.opacity(0.024)
  static let shellWhiteAlpha0_04 = Color.white.opacity(0.04)
  static let shellWhiteAlpha0_08 = Color.white.opacity(0.08)
  static let shellWhiteAlpha0_09 = Color.white.opacity(0.09)
  static let shellWhiteAlpha0_1 = Color.white.opacity(0.1)
  static let shellWhiteAlpha0_15 = Color.white.opacity(0.15)
  static let shellWhiteAlpha0_2 = Color.white.opacity(0.2)
  static let shellWhiteAlpha0_52 = Color.white.opacity(0.52)
  static let shellWhiteAlpha0_54 = Color.white.opacity(0.54)
  static let shellWhiteAlpha0_6 = Color.white.opacity(0.6)
  static let shellWhiteAlpha0_64 = Color.white.opacity(0.64)
  static let shellWhiteAlpha0_7 = Color.white.opacity(0.7)

  /// styles/colors.ts gradients used by SearchInputGradientBackground.tsx.
  static let shellEnsRainbowTintLight: [Color] = [Color(hex: 0xFFFAF1), Color(hex: 0xFFF5FB), Color(hex: 0xF0FEFF)]
  static let shellEnsRainbowTintDark: [Color] = [Color(hex: 0x201C19), Color(hex: 0x201723), Color(hex: 0x112028)]
  static let shellEnsSuccess: [Color] = [Color(hex: 0xFAFF00), Color(hex: 0x2CCC00)]
  static let shellEnsSuccessTintLight: [Color] = [Color(hex: 0xFFFFF0), Color(hex: 0xFCFEFB)]
  static let shellEnsSuccessTintDark: [Color] = [Color(hex: 0x202118), Color(hex: 0x141E18)]
  static let shellEnsWarning: [Color] = [Color(hex: 0xFFD963), RColor.Legacy.yellowFavorite]
  static let shellEnsWarningTintLight: [Color] = [Color(hex: 0xFFFDF6), Color(hex: 0xFFFBF2)]
  static let shellEnsWarningTintDark: [Color] = [Color(hex: 0x201F1E), Color(hex: 0x201C18)]

  /// features/app-icon/models/appIcons.ts icon accent values.
  static let iconNavy: UInt32 = 0x001E59
  static let iconOptimism: UInt32 = 0xFF0420
  static let iconSmol: UInt32 = 0x7D50E6
  static let iconDoge: UInt32 = 0xFCAC34
  static let iconPooly: UInt32 = 0x6434C4
  static let iconFiniliar: UInt32 = 0xF89C9C
  static let iconZorb: UInt32 = 0xFC4C74
  static let iconPoolboy: UInt32 = 0xE46CA4
  static let iconWorld: UInt32 = 0xFC0414
  static let iconFarcaster: UInt32 = 0xA342FF
  static let iconBaggy: UInt32 = 0x37C4F5
  static let iconRnbw: UInt32 = 0xBF8909

  /// String colors used at the gas sheet and embedded web CSS boundaries.
  static func shellHex(_ color: Color) -> String {
    let space = CGColorSpace(name: CGColorSpace.displayP3)!
    let components = UIColor(color).cgColor.converted(to: space, intent: .defaultIntent, options: nil)!.components!
    return String(format: "#%02X%02X%02X", Int((components[0] * 255).rounded()), Int((components[1] * 255).rounded()), Int((components[2] * 255).rounded()))
  }
  static let shellGasErrorDark = shellHex(.red50)
  static let shellGasErrorLight = shellHex(.red60)
  static let shellWebSurfaceLight = String(format: "#%06X", Values.surfacePrimary.light)
  static let shellWebSurfaceDark = String(format: "#%06X", Values.surfacePrimary.dark)
  static let shellWebFillDark = String(format: "rgba(%d,%d,%d,%g)", (Values.fill.dark >> 16) & 255, (Values.fill.dark >> 8) & 255, Values.fill.dark & 255, Double(Values.fill.darkAlpha))
}
