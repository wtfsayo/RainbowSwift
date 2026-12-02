import SwiftUI
import UIKit

/// PerpDetailScreen.tsx background; PerpsAccentColorContext.tsx HYPERLIQUID_GREEN.
let perpsBackground = Color(uiColor: UIColor { traits in
  traits.userInterfaceStyle == .dark
    ? UIColor(rnRed: 21, green: 23, blue: 26)
    : UIColor(rnRed: 250, green: 250, blue: 250)
})
let perpsGreen = Color(uiColor: UIColor { traits in
  UIColor(rnHex: traits.userInterfaceStyle == .dark ? 0x3ECFAD : 0x31C8A4)
})
/// PerpDetailScreen.tsx NeutralPill.
let perpsNeutralPill = Color(uiColor: UIColor { traits in
  traits.userInterfaceStyle == .dark ? UIColor(rnHex: 0x677483, alpha: 0.16) : UIColor(rnHex: 0x09111F, alpha: 0.04)
})

// MARK: - Rainbow palette (ported from rainbow/src/design-system/color/palettes.ts)

extension Color {

  // green
  static let green10 = Color(hex: 0xEAFCE8)
  static let green20 = Color(hex: 0xCDFACD)
  static let green30 = Color(hex: 0xA6F5AC)
  static let green40 = Color(hex: 0x74E082)
  static let green50 = Color(hex: 0x4BD166)
  static let green60 = Color(hex: 0x1DB847)
  static let green70 = Color(hex: 0x189943)
  static let green80 = Color(hex: 0x09752D)
  /// src/styles/colors.ts:193 checkmarkAnimation and LargeCheckmarkIcon.tsx:9 fill.
  static let checkmarkGreen = Color(hex: 0x1FC24A)
  // blue
  static let blue10 = Color(hex: 0xEDF9FF)
  static let blue20 = Color(hex: 0xD1EDFF)
  static let blue30 = Color(hex: 0xA3D7FF)
  static let blue40 = Color(hex: 0x6BBFFF)
  static let blue50 = Color(hex: 0x3898FF)
  static let blue60 = Color(hex: 0x0E76FD)
  static let blue70 = Color(hex: 0x1761E0)
  static let blue80 = Color(hex: 0x0B4AB8)
  // purple
  static let purple10 = Color(hex: 0xF7F5FF)
  static let purple20 = Color(hex: 0xE7E0FF)
  static let purple30 = Color(hex: 0xC6B8FF)
  static let purple40 = Color(hex: 0x9E8FFF)
  static let purple50 = Color(hex: 0x7A70FF)
  static let purple60 = Color(hex: 0x5F5AFA)
  static let purple70 = Color(hex: 0x5248E0)
  static let purple80 = Color(hex: 0x4936C2)
  // pink
  static let pink10 = Color(hex: 0xFFF0FA)
  static let pink20 = Color(hex: 0xFFD6F1)
  static let pink30 = Color(hex: 0xFFB8E2)
  static let pink40 = Color(hex: 0xFF99CF)
  static let pink50 = Color(hex: 0xFF7AB8)
  static let pink60 = Color(hex: 0xFF5CA0)
  static let pink70 = Color(hex: 0xE04887)
  static let pink80 = Color(hex: 0xCC3976)
  // red
  static let red10 = Color(hex: 0xFFF0F0)
  static let red20 = Color(hex: 0xFFD4D1)
  static let red30 = Color(hex: 0xFFACA3)
  static let red40 = Color(hex: 0xFF887A)
  static let red50 = Color(hex: 0xFF584D)
  static let red60 = Color(hex: 0xFA423C)
  static let red70 = Color(hex: 0xD13732)
  static let red80 = Color(hex: 0xB22824)
  // orange
  static let orange10 = Color(hex: 0xFFF6EB)
  static let orange20 = Color(hex: 0xFFE7CC)
  static let orange30 = Color(hex: 0xFFCF99)
  static let orange40 = Color(hex: 0xFFB266)
  static let orange50 = Color(hex: 0xFF983D)
  static let orange60 = Color(hex: 0xFF801F)
  static let orange70 = Color(hex: 0xE06E16)
  static let orange80 = Color(hex: 0xAD530E)
  // yellow
  static let yellow10 = Color(hex: 0xFFFBE0)
  static let yellow20 = Color(hex: 0xFFF5C2)
  static let yellow30 = Color(hex: 0xFFEE99)
  static let yellow40 = Color(hex: 0xFFE566)
  static let yellow50 = Color(hex: 0xFFDF3D)
  static let yellow60 = Color(hex: 0xFFD014)
  static let yellow70 = Color(hex: 0xEBAF09)
  // misc
  static let swapPurple = Color(hex: 0x575CFF)
  static let white10 = Color(hex: 0x1B1C1E)
  static let white20 = Color(hex: 0xF5F8FF).opacity(0.12)
}

// MARK: - Semantic tokens

enum RColor {
  struct ThemedColor {
    let light: UInt32
    let dark: UInt32
    let lightAlpha: CGFloat
    let darkAlpha: CGFloat

    init(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) {
      self.light = light
      self.dark = dark
      self.lightAlpha = lightAlpha
      self.darkAlpha = darkAlpha
    }

    var dynamic: Color {
      Color(uiColor: UIColor { traits in
        let dark = traits.userInterfaceStyle == .dark
        return UIColor(rnHex: dark ? self.dark : self.light, alpha: dark ? self.darkAlpha : self.lightAlpha)
      })
    }

    func resolve(dark: Bool) -> Color {
      let color = Color(hex: dark ? self.dark : light)
      let alpha = dark ? darkAlpha : lightAlpha
      return alpha == 1 ? color : color.opacity(Double(alpha))
    }
  }

  enum Values {
    static let surfacePrimary = ThemedColor(0xFFFFFF, 0x12131A)
    static let surfaceSecondary = ThemedColor(0xF5F5F7, 0x12131A)
    static let surfaceSecondaryElevated = ThemedColor(0xFFFFFF, 0x1E2028)
    static let fill = ThemedColor(0x10151F, 0xF5F8FF, lightAlpha: 0.1, darkAlpha: 0.16)
    static let fillSecondary = ThemedColor(0x09111F, 0xF5F8FF, lightAlpha: 0.05, darkAlpha: 0.12)
    static let fillTertiary = ThemedColor(0x09111F, 0xF5F8FF, lightAlpha: 0.05, darkAlpha: 0.08)
    static let label = ThemedColor(0x000000, 0xFFFFFF)
    static let labelSecondary = ThemedColor(0x1B1D1F, 0xF5F8FF, lightAlpha: 0.7, darkAlpha: 0.76)
    static let labelTertiary = ThemedColor(0x1B1D1F, 0xF5F8FF, lightAlpha: 0.5, darkAlpha: 0.56)
    static let labelQuaternary = ThemedColor(0x1A1C1F, 0xF5F8FF, lightAlpha: 0.36, darkAlpha: 0.4)
    static let separator = ThemedColor(0x09111F, 0xF5F8FF, lightAlpha: 0.05, darkAlpha: 0.12)
    static let separatorSecondary = ThemedColor(0x09111F, 0xF5F8FF, lightAlpha: 0.05, darkAlpha: 0.06)
    static let separatorTertiary = ThemedColor(0x09111F, 0xF5F8FF, lightAlpha: 0.02, darkAlpha: 0.02)
    static let action = ThemedColor(0x0E76FD, 0x1F87FF)
    static let shadow = ThemedColor(0x25292E, 0x000000)
  }

  private static func themed(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
    Color(uiColor: UIColor { traits in
      let isDark = traits.userInterfaceStyle == .dark
      return UIColor(rnHex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
    })
  }

  static let surfacePrimary = Values.surfacePrimary.dynamic
  static let surfacePrimaryElevated = Values.surfacePrimary.dynamic
  static let surfaceSecondary = Values.surfaceSecondary.dynamic
  static let surfaceSecondaryElevated = Values.surfaceSecondaryElevated.dynamic
  /// dapp-browser constants.ts:34-35 tab view background.
  static let browserTabViewBackground = themed(0xF2F2F5, 0x0A0A0A)

  static let label = Values.label.dynamic
  static let labelSecondary = Values.labelSecondary.dynamic
  static let labelTertiary = Values.labelTertiary.dynamic
  static let labelQuaternary = Values.labelQuaternary.dynamic
  static let secondary60 = themed(0x3C4252, 0xE0E8FF, lightAlpha: 0.6, darkAlpha: 0.6)
  static let secondary80 = themed(0x3C4252, 0xE0E8FF, lightAlpha: 0.8, darkAlpha: 0.8)

  static let separator = Values.separator.dynamic
  static let separatorSecondary = Values.separatorSecondary.dynamic
  static let separatorTertiary = Values.separatorTertiary.dynamic
  static let fill = Values.fill.dynamic
  static let fillSecondary = Values.fillSecondary.dynamic
  static let fillTertiary = Values.fillTertiary.dynamic
  /// AddCashSheet.tsx:125 amount chips: globalColors white100 light, blueGrey100 dark (palettes.ts:112).
  static let cashAmountChip = themed(0xFFFFFF, 0x242529)
  /// VisaBadge.tsx:23-25 badge background (same in both modes).
  static let cashVisaBadge = themed(0x1B33C3, 0x1B33C3)
  static let cashVisaBadgeP3 = Color(hex: 0x1B33C3)
  static let cashVisaBadgeSRGB = Color(red: 27 / 255, green: 51 / 255, blue: 195 / 255)
  /// Cash sheet grabbers, preserving the original sRGB and Display P3 color spaces.
  static let cashGrabberSRGBDark = Color(red: 245 / 255, green: 248 / 255, blue: 1).opacity(0.3)
  static let cashGrabberSRGBLight = Color(red: 59 / 255, green: 66 / 255, blue: 83 / 255).opacity(0.3)
  static let cashGrabberP3Dark = Color(hex: 0xF5F8FF).opacity(0.3)
  static let cashGrabberP3Light = Color(hex: 0x3B4253).opacity(0.3)
  /// CashDepositIntroPanel.tsx hero blue.
  static let cashIntroBlue = Color(hex: 0x0086FF)
  /// Candlestick chart gain and loss colors.
  static let candleGain = Color(rnRed: 0, green: 204, blue: 75)
  static let candleLoss = Color(rnRed: 250, green: 83, blue: 67)
  static let numberPadLightFill = Color.white.opacity(0.72)
  static let numberPadLightShadow = Color(hex: 0x25292E).opacity(0.1)
  static let toastBackground = Color(hex: 0x404656)
  /// RainbowButtonBackground.tsx backup gradient.
  static let backupGradientStart = Color(hex: 0x14C7FF)
  static let backupGradientMiddle = Color(hex: 0x7654FF)
  static let backupGradientEnd = Color(hex: 0x930AFF)
  /// WelcomeScreen.tsx animated logo palette and colors.ts paleBlue.
  static let welcomeAnimation: [Color] = [
    Color(rnRed: 255, green: 73, blue: 74), Color(rnRed: 255, green: 170, blue: 0),
    Color(rnRed: 0, green: 163, blue: 217), Color(rnRed: 0, green: 163, blue: 217),
    Color(rnRed: 115, green: 92, blue: 255), Color(rnRed: 255, green: 73, blue: 74),
  ]
  static let welcomeLink = Color(hex: 0x579DFF)
  static let ledgerParticles: [Color] = [
    Color(hex: 0xFF0000), Color(hex: 0x00FF00), Color(hex: 0x0000FF),
    Color(hex: 0x00FFFF), Color(hex: 0xFF00FF), Color(hex: 0xFFFF00), Color(hex: 0xA020F0),
  ]
  static let delegationProgressRing = Color(hex: 0xD8D8D8).opacity(0.3)
  static let secretWarningButton = Color(hex: 0xFF0000)
  static let manualBackupButton = Color(hex: 0x0000FF)
  static let tokenSearchWarning = Color(hex: 0xFFDA24)
  static let tokenSearchFavorite = Color(hex: 0xFFCB0F)
  /// Smart-wallet lock colors, src/features/delegation.
  enum Delegation {
    static let lockBlue = Color(hex: 0x3B7FFF)
    static let lockPurple = Color(hex: 0xB724AD)
    static let lockNavy = Color(hex: 0x19002D)
    static let border: [Color] = [
      Color(rnRed: 59, green: 127, blue: 255, opacity: 0.16),
      Color(rnRed: 183, green: 36, blue: 173, opacity: 0.16),
      Color(rnRed: 25, green: 0, blue: 45, opacity: 0.16),
    ]
    static let cardGradient: [Color] = [
      Color(rnRed: 0, green: 68, blue: 195, opacity: 0.2),
      Color(rnRed: 87, green: 0, blue: 81, opacity: 0.2),
      Color(rnRed: 25, green: 0, blue: 45, opacity: 0.2),
      Color(rnRed: 0, green: 0, blue: 0, opacity: 0.2),
    ]
  }
  /// CashDepositIntroPanel.tsx:24,33-36, blue hero gradient.
  static let cashIntroGradient = themed(0x0086FF, 0x0086FF, lightAlpha: 0.16, darkAlpha: 0.2)

  static let positive = themed(0x1DB847, 0x1DB847)
  static let negative = themed(0xFA423C, 0xFA423C)
  /// palettes.ts foreground 'blue': blue60 light, blue50 dark.
  static let blue = themed(0x0E76FD, 0x3898FF)
  /// palettes.ts foreground 'purple': purple60 light, purple50 dark.
  static let purple = themed(0x5F5AFA, 0x7A70FF)

  enum Gradients {
    static let searchBar: [Color] = [
      themed(0xFCFDFE, 0x1F222A, darkAlpha: 0.4),
      themed(0xF0F2F5, 0x1F222A),
    ]
    /// colors.ts gradients.appleBlueTintToAppleBlue: ['#15B1FE', appleBlue] light, ['#2FC3FF', appleBlue] dark.
    static let appleBlueTintToAppleBlue: [Color] = [themed(0x15B1FE, 0x2FC3FF), Legacy.appleBlue]
    /// colors.ts:200 (light) / :289 (dark) gradients.lightGreyWhite.
    static let lightGreyWhite: [Color] = [
      themed(0xF0F2F5, 0xF0F2F5, lightAlpha: 0.5, darkAlpha: 0.05),
      themed(0xFFFFFF, 0xFFFFFF, lightAlpha: 0.5, darkAlpha: 0.01),
    ]
    /// rnbw-rewards AirdropSummaryCard gradient stops.
    static let rnbwAirdropSummary: [Color] = [Color(hex: 0x3887F2), Color(hex: 0x40F5CC), Color(hex: 0xFF9129), Color(hex: 0xFFE636)]
  }

  /// Ethereum brand color used by the rewards ETH card.
  static let ethereumBrand = Color(hex: 0x627EEA)

  /// features/perps/context/PerpsAccentColorContext.tsx:98 perps surfacePrimary.
  enum Perps {
    static let surfacePrimary = themed(0xFFFFFF, 0x171E20)
    /// features/perps/constants.ts:72-75 USDC_COLORS.primary.
    static let usdcPrimary = Color(hex: 0x2775CA)
  }

  /// features/discover/components/markets/cards/PredictionMarketTileCard.tsx:50-56 ASSET_ACCENT_COLORS.
  enum PredictionAccent {
    static let bitcoin = Color(hex: 0xF8931A)
    static let ethereum = Color(hex: 0x9CA4AD)
    static let silver = Color(hex: 0xC0C1CC)
    static let gold = Color(hex: 0xD6A438)
    static let solana = Color(hex: 0x7A70FF)
  }

  /// screens/claimables/shared/components/ClaimableMenu.tsx:31-35, ClaimValueDisplay.tsx:50,61 — menu pill and skeleton surface.
  enum Claimables {
    static let surface = themed(0x09111F, 0xF5F8FF, lightAlpha: 0.02, darkAlpha: 0.04)
  }

  /// features/polymarket/components/WinOrLossBadge.tsx:32-33, CheckOrXBadge.tsx:31-32 (dark-mode won/lost fills;
  /// light mode uses the green/red foreground tokens) and OutcomeBadge.tsx:26 outcome red.
  enum Polymarket {
    /// polymarket/constants.ts:80-82 and depositConfig.ts.
    static let fundingAccent = Color(hex: 0xC55DE7)
    static let fundingBackgroundDark = Color(hex: 0x0C060D)
    static let fundingBackgroundLight = Color(hex: 0xF5F5F7)
    static let sportsBackgroundDark = Color(hex: 0x0B0B0B)
    static let sportsBackgroundLight = Color(hex: 0xFEFFFF)
    static let wonDark = Color(hex: 0x1F9E39)
    static let lostDark = Color(hex: 0xD53F35)
    static let outcomeRed = themed(0xFF584D, 0xFF655A)
  }

  /// features/dapp-browser/components/Homepage.tsx:634-635 cardContainerNoImage (both schemes).
  static let browserCardNoImage = Color(hex: 0x191A1C)

  /// components/expanded-state/UniqueTokenExpandedState.tsx:416-418 SlackSheet backgroundColor on iOS:
  /// rgba(26,26,26,0.4) light, rgba(22,22,22,0.4) dark, over the light blur of the NFT artwork.
  static let uniqueTokenExpandedSheet = themed(0x1A1A1A, 0x161616, lightAlpha: 0.4, darkAlpha: 0.4)

  /// rnbw-rewards hero/intro colors (AirdropIntroScene.tsx, RnbwHeroCoin.tsx).
  enum Rewards {
    static let introText = Color(hex: 0x989A9E)
    static let heroGlow = Color(hex: 0xF6D56B)
    static let successBadge = Color(hex: 0x1F9E39)
    static let coinEdge = Color(hex: 0x633F0A)
  }

  /// palettes.ts globalColors grey20 / grey60 / grey80 (light-only literals).
  static let grey20 = Color(rnRed: 9, green: 17, blue: 31, opacity: 0.05)
  static let grey60 = Color(rnRed: 26, green: 28, blue: 31, opacity: 0.36)
  static let grey80 = Color(rnRed: 27, green: 29, blue: 31, opacity: 0.7)

  /// components/tooltips/FeatureHintTooltip.tsx: background rgba(255,255,255,0.95) (:139), accent #268FFF (:263-268, 336-337).
  enum FeatureHint {
    static let background = Color.white.opacity(0.95)
    static let accent = Color(hex: 0x268FFF)
  }

  /// components/SmoothPager/ListPanel.tsx:478-482 panel background: white100 light, #191A1C dark.
  static let listPanelBackground = themed(0xFFFFFF, 0x191A1C)

  /// components/Skeleton.tsx:19-22 (`opacity()` replaces alpha): skeleton = light fillSecondary (#09111F@0.05),
  /// dark #191A1C@0.7; shimmer = fill (#10151F / #F5F8FF) at 0.06 light / 0.025 dark.
  static let blockSkeleton = themed(0x09111F, 0x191A1C, lightAlpha: 0.05, darkAlpha: 0.7)
  static let blockSkeletonShimmer = themed(0x10151F, 0xF5F8FF, lightAlpha: 0.06, darkAlpha: 0.025)

  /// features/rnbw-rewards rnbwButtonTheme.ts:31-64 'primary' button.
  enum RnbwButton {
    static let fill: [Color] = [Color(hex: 0xFFE380), Color(hex: 0xE3A700)]
    static let border: [Color] = [Color(hex: 0xB5910D).opacity(0.1125), Color(hex: 0xB5910D).opacity(0.15)]
    static let highlight: [Color] = [Color(hex: 0xFFE67E).opacity(0), Color(hex: 0xFFE67E).opacity(0.5), Color(hex: 0xFFE67E).opacity(0)]
    static let text: [Color] = [Color(hex: 0x4F3605), Color(hex: 0x90630E)]
    static let textShadow = Color.white.opacity(0.26)
    /// Dark-mode glow: #FFDD20, opacity 0.3, radius 15, offset 0.
    static let glowDark = Color(hex: 0xFFDD20).opacity(0.3)
  }

  /// Legacy theme colors — src/styles/colors.ts (dark mode overrides), used by
  /// pre-design-system components such as BalanceCoinRow and RainbowCoinIcon.
  enum Legacy {
    static let dark = themed(0x25292E, 0xE0E8FF)
    static let sky = themed(0x25292E, 0xE0E8FF)
    static let blueGreyDark50 = themed(0x9DA0A8, 0x797D8B)
    static let appleBlue = Values.action.dynamic
    /// colors.ts:145 (light) / :46 (dark) `shadow`.
    static let shadow = Values.shadow.dynamic
    static let green = themed(0x1DB847, 0x3ECF5B)
    static let purpleUniswap = themed(0xFF007A, 0xFF007A)
    /// colors.ts: orange/red = globalColors.orange60/red60 (light), orange50/red50 (dark); yellowFavorite has no dark override.
    static let orange = themed(0xFF801F, 0xFF983D)
    static let red = themed(0xFA423C, 0xFF584D)
    static let yellowFavorite = themed(0xFFB200, 0xFFB200)
    /// colors.ts:160 yellowOrange; no dark override.
    static let yellowOrange = Color(hex: 0xFFC400)
    /// colors.ts:36,121 lightOrange; same in both themes.
    static let lightOrange = Color(hex: 0xFFA64D)
    /// colors.ts:158 yellow; no dark override.
    static let yellow = Color(hex: 0xFFD657)
    /// colors.ts:104 (light) / :24 (dark) brightRed.
    static let brightRed = themed(0xFF7171, 0xFF5252)
    /// colors.ts:119 (light) / :34 (dark) lightestGrey.
    static let lightestGrey = themed(0xE9EBEF, 0xFFFFFF)
    static let blueGreyDark = themed(0x3C4252, 0xE0E8FF)
    static let blueGreyDarkLight = themed(0xF3F4F5, 0x1E2027)
    static let skeleton = themed(0xF6F7F8, 0x191B21)
    static let shimmer = themed(0xEDEEF1, 0x1F2229)
    /// colors.ts globalColors.dpiMid; no dark override.
    static let dpiMid = Color(hex: 0x8E62E9)
    /// colors.ts blueGreyDark30: #C5C6CB light (:97), #50535E dark (:19).
    static let blueGreyDark30 = themed(0xC5C6CB, 0x50535E)
    /// palettes.ts 'divider60 (Deprecated)': rgba(60,66,82,0.02) light, rgba(60,66,82,0.05) dark.
    static let divider60 = themed(0x3C4252, 0x3C4252, lightAlpha: 0.02, darkAlpha: 0.05)
    /// colors.ts rowDividerLight: rgba(60,66,82,0.02) light (:144), rgba(60,66,82,0.05) dark (:45, darkModeColors).
    static let rowDividerLight = themed(0x3C4252, 0x3C4252, lightAlpha: 0.02, darkAlpha: 0.05)
    /// colors.ts rowDividerExtraLight: rgba(60,66,82,0.015) light (:142), rgba(60,66,82,0.0375) dark (:43, darkModeColors).
    static let rowDividerExtraLight = themed(0x3C4252, 0x3C4252, lightAlpha: 0.015, darkAlpha: 0.0375)
    /// utils/CoinIcons/FallbackIcon.js:39 default `color = '#3A3D51'` (same in light and dark).
    static let fallbackIcon = Color(hex: 0x3A3D51)
  }

  /// Per-account avatar palette — exact 23 colors from src/styles/colors.ts
  static let avatarPaletteHex: [UInt32] = [
    0xFC5C54, 0xFFD95A, 0xE95D72, 0x6A87C8, 0x5FD0F3, 0x75C06B, 0xFFDD86, 0x5FC6D4,
    0xFF949A, 0xFF8024, 0x9BA1A4, 0xEC66FF, 0xFF8CBC, 0xFF9A23, 0xC5DADB, 0xA8CE63,
    0x71ABFF, 0xFFE279, 0xB6B1B6, 0xFF6780, 0xA575FF, 0x4D82FF, 0xFFB35A,
  ]
  static let avatarPalette = avatarPaletteHex.map { Color(hex: $0) }
}

// The nil environment value means "follow the system", preserving the existing
// dynamic RColor API outside a mode-setting Rainbow background.
enum RColorMode {
  case light, lightTinted, dark, darkTinted

  var isDark: Bool { self == .dark || self == .darkTinted }
}

enum ColorContrast {
  static let tintThreshold = 2.125

  static func luminance(red: Double, green: Double, blue: Double, cutoff: Double = 0.04045) -> Double {
    func linear(_ channel: Double) -> Double {
      channel <= cutoff ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }

  static func whiteContrast(luminance: Double) -> Double {
    1.05 / (luminance + 0.05)
  }
}

struct RAccentColor {
  let color: Color
  let mode: RColorMode
  let contrastWithWhite: Double

  init(_ color: Color) {
    self.color = color
    let (r, g, b, _) = color.p3Components
    let luminance = ColorContrast.luminance(red: r, green: g, blue: b)
    let contrast = ColorContrast.whiteContrast(luminance: luminance)
    contrastWithWhite = contrast
    mode = contrast > ColorContrast.tintThreshold ? .darkTinted : .lightTinted
  }
}

private struct RColorModeKey: EnvironmentKey {
  static let defaultValue: RColorMode? = nil
}

private struct RAccentColorKey: EnvironmentKey {
  static let defaultValue: RAccentColor? = nil
}

extension EnvironmentValues {
  var colorMode: RColorMode? {
    get { self[RColorModeKey.self] }
    set { self[RColorModeKey.self] = newValue }
  }

  var rainbowAccentColor: RAccentColor? {
    get { self[RAccentColorKey.self] }
    set { self[RAccentColorKey.self] = newValue }
  }
}

enum RBackground {
  case surfacePrimary, surfacePrimaryElevated, surfaceSecondary, surfaceSecondaryElevated
  case fill, fillSecondary, fillTertiary, fillQuaternary
  case blue, green, red, purple, pink, orange, yellow, black, white, accent
  case action, body, card, cardBackdrop, swap

  func resolve(mode: RColorMode, accent: RAccentColor?) -> (color: Color, mode: RColorMode) {
    let dark = mode.isDark
    switch self {
    case .accent:
      if let accent { return (accent.color, accent.mode) }
      return (dark ? .blue50 : .blue60, .dark)
    case .surfacePrimary, .surfacePrimaryElevated:
      return (RColor.Values.surfacePrimary.resolve(dark: dark), dark ? .dark : .light)
    case .surfaceSecondary:
      return (RColor.Values.surfaceSecondary.resolve(dark: dark), dark ? .dark : .light)
    case .surfaceSecondaryElevated:
      return (RColor.Values.surfaceSecondaryElevated.resolve(dark: dark), dark ? .dark : .light)
    case .fill:
      return (RColor.Values.fill.resolve(dark: dark), dark ? .dark : .light)
    case .fillSecondary:
      return (RColor.Values.fillSecondary.resolve(dark: dark), dark ? .dark : .light)
    case .fillTertiary:
      return (RColor.Values.fillTertiary.resolve(dark: dark), dark ? .dark : .light)
    case .fillQuaternary:
      return (dark ? Color(hex: 0xF5F8FF).opacity(0.04) : Color(hex: 0xF7F7F7), dark ? .dark : .light)
    case .blue: return (dark ? .blue50 : .blue60, .dark)
    case .green: return (dark ? .green50 : .green60, .dark)
    case .red: return (dark ? .red50 : .red60, .dark)
    case .purple: return (dark ? .purple50 : .purple60, .dark)
    case .pink: return (dark ? .pink50 : .pink60, .dark)
    case .orange: return (dark ? .orange50 : .orange60, .dark)
    case .yellow: return (dark ? .yellow50 : .yellow60, .light)
    case .black: return (Color(hex: 0x000000), .dark)
    case .white: return (Color(hex: 0xFFFFFF), .light)
    case .action: return (RColor.Values.action.resolve(dark: dark), .darkTinted)
    case .body: return (RColor.Values.surfacePrimary.resolve(dark: dark), mode)
    case .card: return (RColor.Values.surfaceSecondaryElevated.resolve(dark: dark), dark ? .dark : .light)
    case .cardBackdrop: return (RColor.Values.surfaceSecondary.resolve(dark: dark), dark ? .dark : .light)
    case .swap: return (Color(hex: 0x575CFF), .darkTinted)
    }
  }
}

enum RForeground {
  case label, labelSecondary, labelTertiary, labelQuaternary, labelQuinary
  case blue, green, red, purple, pink, orange, yellow, black, white, accent
  case fill, fillSecondary, fillTertiary, fillQuaternary
  case scrim, scrimSecondary, scrimTertiary, separator, separatorSecondary, separatorTertiary
  case buttonStroke, buttonStrokeSecondary, shadowNear, shadowFar
  case action, primary, secondary, secondary06, secondary10, secondary15, secondary20
  case secondary25, secondary30, secondary40, secondary50, secondary60, secondary70, secondary80
  case divider20, divider40, divider60, divider80, divider100, swap
  case mainnet, arbitrum, optimism, polygon, base, zora, bsc, avalanche, blast, degen

  func resolve(mode: RColorMode, accent: RAccentColor? = nil) -> Color {
    let dark = mode.isDark
    switch self {
    case .label: return RColor.Values.label.resolve(dark: dark)
    case .labelSecondary: return RColor.Values.labelSecondary.resolve(dark: dark)
    case .labelTertiary: return RColor.Values.labelTertiary.resolve(dark: dark)
    case .labelQuaternary: return RColor.Values.labelQuaternary.resolve(dark: dark)
    case .labelQuinary: return Color(hex: dark ? 0xF5F8FF : 0x16191F).opacity(dark ? 0.28 : 0.24)
    case .blue: return RBackground.blue.resolve(mode: mode, accent: accent).color
    case .green: return RBackground.green.resolve(mode: mode, accent: accent).color
    case .red: return RBackground.red.resolve(mode: mode, accent: accent).color
    case .purple: return RBackground.purple.resolve(mode: mode, accent: accent).color
    case .pink: return RBackground.pink.resolve(mode: mode, accent: accent).color
    case .orange: return RBackground.orange.resolve(mode: mode, accent: accent).color
    case .yellow: return RBackground.yellow.resolve(mode: mode, accent: accent).color
    case .black: return Color(hex: 0)
    case .white: return Color(hex: 0xFFFFFF)
    case .accent: return RBackground.accent.resolve(mode: mode, accent: accent).color
    case .fill: return RBackground.fill.resolve(mode: mode, accent: accent).color
    case .fillSecondary: return RBackground.fillSecondary.resolve(mode: mode, accent: accent).color
    case .fillTertiary: return RBackground.fillTertiary.resolve(mode: mode, accent: accent).color
    case .fillQuaternary: return RBackground.fillQuaternary.resolve(mode: mode, accent: accent).color
    case .scrim: return Color(hex: 0).opacity(dark ? 0.4 : 0.2)
    case .scrimSecondary: return Color(hex: 0).opacity(dark ? 0.6 : 0.4)
    case .scrimTertiary: return Color(hex: 0).opacity(dark ? 0.8 : 0.6)
    case .separator: return RColor.Values.separator.resolve(dark: dark)
    case .separatorSecondary: return RColor.Values.separatorSecondary.resolve(dark: dark)
    case .separatorTertiary: return RColor.Values.separatorTertiary.resolve(dark: dark)
    case .buttonStroke: return Color(hex: dark ? 0xFFFFFF : 0).opacity(dark ? 0.03 : 0.05)
    case .buttonStrokeSecondary: return Color(hex: dark ? 0x09111F : 0xF5F8FF).opacity(dark ? 0.05 : 0.12)
    case .shadowNear: return Color(hex: 0)
    case .shadowFar: return RColor.Values.shadow.resolve(dark: dark)
    case .action: return RColor.Values.action.resolve(dark: dark)
    case .primary: return Color(hex: dark ? (mode == .darkTinted ? 0xFFFFFF : 0xE0E8FF) : 0x25292E)
    case .secondary:
      return Color(hex: dark ? (mode == .darkTinted ? 0xFFFFFF : 0xE0E8FF) : 0x3C4252)
        .opacity(mode == .darkTinted ? 0.9 : 1)
    case .secondary06, .secondary10, .secondary15, .secondary20, .secondary25, .secondary30,
         .secondary40, .secondary50, .secondary60, .secondary70, .secondary80:
      let alpha: Double
      switch self {
      case .secondary06: alpha = 0.06
      case .secondary10: alpha = 0.1
      case .secondary15: alpha = 0.15
      case .secondary20: alpha = 0.2
      case .secondary25: alpha = 0.25
      case .secondary30: alpha = 0.3
      case .secondary40: alpha = 0.4
      case .secondary50: alpha = 0.5
      case .secondary60: alpha = 0.6
      case .secondary70: alpha = 0.7
      default: alpha = 0.8
      }
      return Color(hex: dark ? (mode == .darkTinted ? 0xFFFFFF : 0xE0E8FF) : 0x3C4252).opacity(alpha)
    case .divider20, .divider40, .divider60, .divider80, .divider100:
      let alphas: (Double, Double, Double)
      switch self {
      case .divider20: alphas = (0.01, 0.025, 0.01)
      case .divider40: alphas = (0.015, 0.0375, 0.0375)
      case .divider60: alphas = (0.02, 0.05, 0.05)
      case .divider80: alphas = (0.03, 0.075, 0.075)
      default: alphas = (0.12, 0.6, 0.15)
      }
      return Color(hex: mode == .darkTinted ? 0xFFFFFF : 0x3C4252)
        .opacity(mode == .darkTinted ? alphas.2 : dark ? alphas.1 : alphas.0)
    case .swap: return Color(hex: 0x575CFF)
    case .mainnet: return Color(hex: dark ? 0x999BA1 : 0x6D6D6D)
    case .arbitrum: return Color(hex: dark ? 0x52B8FF : 0x1690E4)
    case .optimism: return Color(hex: dark ? 0xFF8A8A : 0xFF4040)
    case .polygon: return Color(hex: dark ? 0xBE97FF : 0x8247E5)
    case .base: return Color(hex: dark ? 0x3979FF : 0x0052FF)
    case .zora: return Color(hex: dark ? 0x6183F0 : 0x2B5DF0)
    case .bsc: return Color(hex: dark ? 0xFFDA66 : 0xEBAF09)
    case .avalanche: return Color(hex: dark ? 0xFF5D5E : 0xEBAF09)
    case .blast: return Color(hex: 0xFCFC06)
    case .degen: return Color(hex: 0xA36EFD)
    }
  }
}

private struct RBackgroundModifier: ViewModifier {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode
  @Environment(\.rainbowAccentColor) private var accent
  let token: RBackground

  func body(content: Content) -> some View {
    let mode = inheritedMode ?? (scheme == .dark ? .dark : .light)
    let background = token.resolve(mode: mode, accent: accent)
    content.background(background.color).environment(\.colorMode, background.mode)
  }
}

private struct RShapedBackgroundModifier<S: Shape>: ViewModifier {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode
  @Environment(\.rainbowAccentColor) private var accent
  let token: RBackground
  let shape: S

  func body(content: Content) -> some View {
    let mode = inheritedMode ?? (scheme == .dark ? .dark : .light)
    let background = token.resolve(mode: mode, accent: accent)
    content.background(background.color, in: shape).environment(\.colorMode, background.mode)
  }
}

private struct RBackgroundModeModifier: ViewModifier {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode
  @Environment(\.rainbowAccentColor) private var accent
  let token: RBackground

  func body(content: Content) -> some View {
    let mode = inheritedMode ?? (scheme == .dark ? .dark : .light)
    content.environment(\.colorMode, token.resolve(mode: mode, accent: accent).mode)
  }
}

private struct RForegroundModifier: ViewModifier {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorMode) private var inheritedMode
  @Environment(\.rainbowAccentColor) private var accent
  let token: RForeground

  func body(content: Content) -> some View {
    content.foregroundStyle(token.resolve(mode: inheritedMode ?? (scheme == .dark ? .dark : .light), accent: accent))
  }
}

extension View {
  func rainbowColorMode(_ mode: RColorMode) -> some View {
    environment(\.colorMode, mode)
  }

  func rainbowAccentColor(_ color: Color) -> some View {
    environment(\.rainbowAccentColor, RAccentColor(color))
  }

  func rainbowBackground(_ token: RBackground) -> some View {
    modifier(RBackgroundModifier(token: token))
  }

  func rainbowBackground<S: Shape>(_ token: RBackground, in shape: S) -> some View {
    modifier(RShapedBackgroundModifier(token: token, shape: shape))
  }

  func rainbowBackgroundMode(_ token: RBackground) -> some View {
    modifier(RBackgroundModeModifier(token: token))
  }

  func rainbowForeground(_ token: RForeground) -> some View {
    modifier(RForegroundModifier(token: token))
  }
}


// MARK: - Color space
//
// RN View/Text colors use Display P3 (ios/AppDelegate.swift:171-172). Expo gradient and Skia color
// inputs bypass that default and interpret the same channel values as sRGB.

extension UIColor {
  convenience init(rnHex hex: UInt32, alpha: CGFloat = 1) {
    self.init(displayP3Red: CGFloat((hex >> 16) & 0xFF) / 255,
              green: CGFloat((hex >> 8) & 0xFF) / 255,
              blue: CGFloat(hex & 0xFF) / 255,
              alpha: alpha)
  }

  /// An RN `rgb(r, g, b)` / `rgba(...)` literal (0-255 channels) in RN's Display P3 color space.
  convenience init(rnRed red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat = 1) {
    self.init(displayP3Red: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
  }
}

extension Color {
  /// An sRGB hex literal for native graphics pipelines that bypass RN's Display P3 default.
  init(srgbHex hex: UInt32) {
    self.init(.sRGB,
              red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255,
              opacity: 1)
  }
  /// Reinterpret RN's original P3 channel values at a Skia or Expo graphics boundary.
  func reinterpretedAsSRGB() -> Color {
    let source = UIColor(self)
    return Color(uiColor: UIColor { traits in
      let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
      let components = source.resolvedColor(with: traits).cgColor
        .converted(to: p3, intent: .defaultIntent, options: nil)!.components!
      return UIColor(red: components[0], green: components[1], blue: components[2], alpha: components[3])
    })
  }


  init(hex: UInt32) {
    self.init(.displayP3,
              red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255,
              opacity: 1)
  }

  /// An RN `rgb(r, g, b)` / `rgba(...)` literal (0-255 channels) in RN's Display P3 color space.
  init(rnRed red: Double, green: Double, blue: Double, opacity: Double = 1) {
    self.init(.displayP3, red: red / 255, green: green / 255, blue: blue / 255, opacity: opacity)
  }

  /// Display P3 components — the space RN interpolates in (its color values are P3 components).
  fileprivate var p3Components: (Double, Double, Double, Double) {
    let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
    let resolved = UIColor(self).cgColor.converted(to: p3, intent: .defaultIntent, options: nil)
    let c = resolved?.components ?? [0, 0, 0, 1]
    return c.count >= 4 ? (Double(c[0]), Double(c[1]), Double(c[2]), Double(c[3])) : (Double(c[0]), Double(c[0]), Double(c[0]), Double(c.last ?? 1))
  }

  /// Linear RGBA interpolation of the P3 components; `t` is clamped to 0...1.
  func interpolated(to other: Color, t: Double) -> Color {
    let t = min(max(t, 0), 1)
    let (r1, g1, b1, a1) = p3Components, (r2, g2, b2, a2) = other.p3Components
    let lerp = { (a: Double, b: Double) in a + (b - a) * t }
    return Color(.displayP3, red: lerp(r1, r2), green: lerp(g1, g2), blue: lerp(b1, b2), opacity: lerp(a1, a2))
  }

  /// Reanimated interpolateColor's default RGB interpolation (gamma 2.2) on RN's P3 components.
  func reanimatedInterpolate(to other: Color, t: Double) -> Color {
    let t = min(max(t, 0), 1)
    let (r1, g1, b1, a1) = p3Components, (r2, g2, b2, a2) = other.p3Components
    func channel(_ a: Double, _ b: Double) -> Double { pow(pow(a, 2.2) * (1 - t) + pow(b, 2.2) * t, 1 / 2.2) }
    return Color(.displayP3, red: channel(r1, r2), green: channel(g1, g2), blue: channel(b1, b2),
                 opacity: a1 * (1 - t) + a2 * t)
  }
}
