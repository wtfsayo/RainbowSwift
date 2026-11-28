import SwiftUI
import UIKit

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
  private static func themed(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
    Color(uiColor: UIColor { traits in
      let isDark = traits.userInterfaceStyle == .dark
      return UIColor(rnHex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
    })
  }

  static let surfacePrimary = themed(0xFFFFFF, 0x12131A)
  static let surfacePrimaryElevated = themed(0xFFFFFF, 0x12131A)
  static let surfaceSecondary = themed(0xF5F5F7, 0x12131A)
  static let surfaceSecondaryElevated = themed(0xFFFFFF, 0x1E2028)
  /// dapp-browser constants.ts:34-35 tab view background.
  static let browserTabViewBackground = themed(0xF2F2F5, 0x0A0A0A)

  static let label = themed(0x000000, 0xFFFFFF)
  static let labelSecondary = themed(0x1B1D1F, 0xF5F8FF, lightAlpha: 0.7, darkAlpha: 0.76)
  static let labelTertiary = themed(0x1B1D1F, 0xF5F8FF, lightAlpha: 0.5, darkAlpha: 0.56)
  static let labelQuaternary = themed(0x1A1C1F, 0xF5F8FF, lightAlpha: 0.36, darkAlpha: 0.4)
  static let secondary60 = themed(0x3C4252, 0xE0E8FF, lightAlpha: 0.6, darkAlpha: 0.6)
  static let secondary80 = themed(0x3C4252, 0xE0E8FF, lightAlpha: 0.8, darkAlpha: 0.8)

  static let separator = themed(0x09111F, 0xF5F8FF, lightAlpha: 0.05, darkAlpha: 0.12)
  static let separatorSecondary = themed(0x09111F, 0xF5F8FF, lightAlpha: 0.05, darkAlpha: 0.06)
  static let separatorTertiary = themed(0x09111F, 0xF5F8FF, lightAlpha: 0.02, darkAlpha: 0.02)
  static let fill = themed(0x10151F, 0xF5F8FF, lightAlpha: 0.1, darkAlpha: 0.16)
  static let fillSecondary = themed(0x09111F, 0xF5F8FF, lightAlpha: 0.05, darkAlpha: 0.12)
  static let fillTertiary = themed(0x09111F, 0xF5F8FF, lightAlpha: 0.05, darkAlpha: 0.08)
  /// AddCashSheet.tsx:125 amount chips: globalColors white100 light, blueGrey100 dark (palettes.ts:112).
  static let cashAmountChip = themed(0xFFFFFF, 0x242529)
  /// VisaBadge.tsx:23-25 badge background (same in both modes).
  static let cashVisaBadge = themed(0x1B33C3, 0x1B33C3)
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

  /// palettes.ts globalColors grey60 / grey80 (light-only literals, used by FeatureHintTooltip).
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
    static let appleBlue = themed(0x0E76FD, 0x1F87FF)
    /// colors.ts:145 (light) / :46 (dark) `shadow`.
    static let shadow = themed(0x25292E, 0x000000)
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
  static let avatarPalette: [Color] = [
    Color(hex: 0xFC5C54), Color(hex: 0xFFD95A), Color(hex: 0xE95D72), Color(hex: 0x6A87C8),
    Color(hex: 0x5FD0F3), Color(hex: 0x75C06B), Color(hex: 0xFFDD86), Color(hex: 0x5FC6D4),
    Color(hex: 0xFF949A), Color(hex: 0xFF8024), Color(hex: 0x9BA1A4), Color(hex: 0xEC66FF),
    Color(hex: 0xFF8CBC), Color(hex: 0xFF9A23), Color(hex: 0xC5DADB), Color(hex: 0xA8CE63),
    Color(hex: 0x71ABFF), Color(hex: 0xFFE279), Color(hex: 0xB6B1B6), Color(hex: 0xFF6780),
    Color(hex: 0xA575FF), Color(hex: 0x4D82FF), Color(hex: 0xFFB35A),
  ]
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
      return (Color(hex: dark ? 0x12131A : 0xFFFFFF), dark ? .dark : .light)
    case .surfaceSecondary:
      return (Color(hex: dark ? 0x12131A : 0xF5F5F7), dark ? .dark : .light)
    case .surfaceSecondaryElevated:
      return (Color(hex: dark ? 0x1E2028 : 0xFFFFFF), dark ? .dark : .light)
    case .fill:
      return (dark ? Color(hex: 0xF5F8FF).opacity(0.16) : Color(hex: 0x10151F).opacity(0.1), dark ? .dark : .light)
    case .fillSecondary:
      return (dark ? Color(hex: 0xF5F8FF).opacity(0.12) : Color(hex: 0x09111F).opacity(0.05), dark ? .dark : .light)
    case .fillTertiary:
      return (dark ? Color(hex: 0xF5F8FF).opacity(0.08) : Color(hex: 0x09111F).opacity(0.05), dark ? .dark : .light)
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
    case .action: return (Color(hex: dark ? 0x1F87FF : 0x0E76FD), .darkTinted)
    case .body: return (Color(hex: dark ? 0x12131A : 0xFFFFFF), mode)
    case .card: return (Color(hex: dark ? 0x1E2028 : 0xFFFFFF), dark ? .dark : .light)
    case .cardBackdrop: return (Color(hex: dark ? 0x12131A : 0xF5F5F7), dark ? .dark : .light)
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
    case .label: return Color(hex: dark ? 0xFFFFFF : 0x000000)
    case .labelSecondary: return Color(hex: dark ? 0xF5F8FF : 0x1B1D1F).opacity(dark ? 0.76 : 0.7)
    case .labelTertiary: return Color(hex: dark ? 0xF5F8FF : 0x1B1D1F).opacity(dark ? 0.56 : 0.5)
    case .labelQuaternary: return Color(hex: dark ? 0xF5F8FF : 0x1A1C1F).opacity(dark ? 0.4 : 0.36)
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
    case .separator: return Color(hex: dark ? 0xF5F8FF : 0x09111F).opacity(dark ? 0.12 : 0.05)
    case .separatorSecondary: return Color(hex: dark ? 0xF5F8FF : 0x09111F).opacity(dark ? 0.06 : 0.05)
    case .separatorTertiary: return Color(hex: dark ? 0xF5F8FF : 0x09111F).opacity(0.02)
    case .buttonStroke: return Color(hex: dark ? 0xFFFFFF : 0).opacity(dark ? 0.03 : 0.05)
    case .buttonStrokeSecondary: return Color(hex: dark ? 0x09111F : 0xF5F8FF).opacity(dark ? 0.05 : 0.12)
    case .shadowNear: return Color(hex: 0)
    case .shadowFar: return Color(hex: dark ? 0 : 0x25292E)
    case .action: return Color(hex: dark ? 0x1F87FF : 0x0E76FD)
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
// Rainbow sets React Native's default color space to Display P3 (ios/AppDelegate.swift:171-172,
// `defaultColorSpace() -> RCTColorSpace.displayP3`), so every hex/rgba color string in the RN app is interpreted as
// Display P3 components, not sRGB. Neutral greys are identical in both spaces; saturated colors (greens, accents, gold)
// render more vividly. Every color the port builds from RN component values goes through these initializers.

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
