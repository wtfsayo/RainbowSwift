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

// MARK: - Semantic tokens (dark mode, Rainbow's default)

enum RColor {
  // Surfaces (palettes.ts dark)
  static let surfacePrimary = Color(hex: 0x12131A)          // darker
  static let surfacePrimaryElevated = Color(hex: 0x12131A)
  static let surfaceSecondary = Color.white.opacity(0.16)    // white30
  static let surfaceSecondaryElevated = Color(hex: 0x1E2028)

  // Text: label ramp + deprecated secondary ramp (sky in dark)
  static let label = Color.white
  static let labelSecondary = Color.white.opacity(0.8)
  static let labelTertiary = Color.white.opacity(0.7)
  static let labelQuaternary = Color(hex: 0xF5F8FF).opacity(0.4)
  static let secondary60 = Color(hex: 0xE0E8FF).opacity(0.6)
  static let secondary80 = Color(hex: 0xE0E8FF).opacity(0.8)

  // Separators / fills
  static let separator = Color.white.opacity(0.2)
  static let separatorSecondary = Color(hex: 0xF5F8FF).opacity(0.06)
  static let fill = Color.white.opacity(0.12)

  // Status
  static let positive = Color(hex: 0x1DB847)
  static let negative = Color(hex: 0xFA423C)

  /// Legacy theme colors — src/styles/colors.ts (dark mode overrides), used by
  /// pre-design-system components such as BalanceCoinRow and RainbowCoinIcon.
  enum Legacy {
    static let dark = Color(hex: 0xE0E8FF)           // colors.dark
    static let sky = Color(hex: 0xE0E8FF)            // 'primary (Deprecated)' dark → deprecatedColors.sky
    static let blueGreyDark50 = Color(hex: 0x797D8B) // colors.blueGreyDark50
    static let appleBlue = Color(hex: 0x1F87FF)       // colors.appleBlue
    static let green = Color(hex: 0x3ECF5B)          // colors.green
    static let purpleUniswap = Color(hex: 0xFF007A)  // colors.purpleUniswap (fallback coin color)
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
  /// Linear RGBA interpolation (reanimated `interpolateColor` in RGB space); `t` is clamped to 0...1.
  func interpolated(to other: Color, t: Double) -> Color {
    let t = min(max(t, 0), 1)
    var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
    UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
    UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
    let lerp = { (a: CGFloat, b: CGFloat) in Double(a + (b - a) * CGFloat(t)) }
    return Color(.sRGB, red: lerp(r1, r2), green: lerp(g1, g2), blue: lerp(b1, b2), opacity: lerp(a1, a2))
  }
}
