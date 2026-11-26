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
  static let white20 = Color(hex: 0xF5F8FF).opacity(0.12)
}

// MARK: - Semantic tokens

enum RColor {
  private static func themed(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
    Color(uiColor: UIColor { traits in
      let isDark = traits.userInterfaceStyle == .dark
      let hex = isDark ? dark : light
      return UIColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: isDark ? darkAlpha : lightAlpha
      )
    })
  }

  static let surfacePrimary = themed(0xFFFFFF, 0x12131A)
  static let surfacePrimaryElevated = themed(0xFFFFFF, 0x12131A)
  static let surfaceSecondary = themed(0xF5F5F7, 0x12131A)
  static let surfaceSecondaryElevated = themed(0xFFFFFF, 0x1E2028)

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

  static let positive = themed(0x1DB847, 0x1DB847)
  static let negative = themed(0xFA423C, 0xFA423C)
  /// palettes.ts foreground 'blue': blue60 light, blue50 dark.
  static let blue = themed(0x0E76FD, 0x3898FF)

  enum Gradients {
    static let searchBar: [Color] = [
      themed(0xFCFDFE, 0x1F222A, darkAlpha: 0.4),
      themed(0xF0F2F5, 0x1F222A),
    ]
    /// colors.ts gradients.appleBlueTintToAppleBlue: ['#15B1FE', appleBlue] light, ['#2FC3FF', appleBlue] dark.
    static let appleBlueTintToAppleBlue: [Color] = [themed(0x15B1FE, 0x2FC3FF), Legacy.appleBlue]
  }

  /// Legacy theme colors — src/styles/colors.ts (dark mode overrides), used by
  /// pre-design-system components such as BalanceCoinRow and RainbowCoinIcon.
  enum Legacy {
    static let dark = themed(0x25292E, 0xE0E8FF)
    static let sky = themed(0x25292E, 0xE0E8FF)
    static let blueGreyDark50 = themed(0x9DA0A8, 0x797D8B)
    static let appleBlue = themed(0x0E76FD, 0x1F87FF)
    static let green = themed(0x1DB847, 0x3ECF5B)
    static let purpleUniswap = themed(0xFF007A, 0xFF007A)
    /// colors.ts: orange/red = globalColors.orange60/red60 (light), orange50/red50 (dark); yellowFavorite has no dark override.
    static let orange = themed(0xFF801F, 0xFF983D)
    static let red = themed(0xFA423C, 0xFF584D)
    static let yellowFavorite = themed(0xFFB200, 0xFFB200)
    static let blueGreyDark = themed(0x3C4252, 0xE0E8FF)
    static let blueGreyDarkLight = themed(0xF3F4F5, 0x1E2027)
    static let skeleton = themed(0xF6F7F8, 0x191B21)
    static let shimmer = themed(0xEDEEF1, 0x1F2229)
    /// colors.ts globalColors.dpiMid; no dark override.
    static let dpiMid = Color(hex: 0x8E62E9)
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

// MARK: - Hex init

extension Color {
  init(hex: UInt32) {
    self.init(
      .sRGB,
      red: Double((hex >> 16) & 0xFF) / 255,
      green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255,
      opacity: 1
    )
  }
}

extension Color {
  /// Linear RGBA interpolation; `t` is clamped to 0...1.
  func interpolated(to other: Color, t: Double) -> Color {
    let t = min(max(t, 0), 1)
    var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
    UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
    let lerp = { (a: CGFloat, b: CGFloat) in Double(a + (b - a) * CGFloat(t)) }
    return Color(.sRGB, red: lerp(r1, r2), green: lerp(g1, g2), blue: lerp(b1, b2), opacity: lerp(a1, a2))
  }

  /// Reanimated interpolateColor's default RGB interpolation (gamma 2.2).
  func reanimatedInterpolate(to other: Color, t: Double) -> Color {
    let t = min(max(t, 0), 1)
    var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
    UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
    func channel(_ a: CGFloat, _ b: CGFloat) -> Double {
      pow(pow(Double(a), 2.2) * (1 - t) + pow(Double(b), 2.2) * t, 1 / 2.2)
    }
    return Color(.sRGB, red: channel(r1, r2), green: channel(g1, g2), blue: channel(b1, b2),
                 opacity: Double(a1) * (1 - t) + Double(a2) * t)
  }
}
