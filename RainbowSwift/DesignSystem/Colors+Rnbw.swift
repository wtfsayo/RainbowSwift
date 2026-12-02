import SwiftUI

extension RColor {
  enum Rnbw {
    static let assetPrimaryColor = "#F2C745"
    static let darkBackground = Color(hex: 0x090909)
    static let membershipCardDark = Color(hex: 0x121416)
    static let membershipCardBorder = Color.white.opacity(0.03)
    // membershipCardVisuals.ts:6-22.
    static let membershipCardCutoutDark = Color(hex: 0xD6D6D6).opacity(0.02)
    static let membershipCardCutoutLight = Color.white.opacity(0.65)
    static let membershipCardInnerShadow = Color.white.opacity(0.06)
    static let basicBadgeLightShadow = Color.black.opacity(0.1)
    static let badgeShadow = Color.black.opacity(0.06)
    static let learnBackgroundLight = Color(hex: 0xFEFEFE)
    static let learnGradientDark = Color(hex: 0xFADB71)
    static let learnGradientLight = Color(hex: 0xEFC035)
    static let learnTitle = Color(hex: 0xD7A921)
    static let learnBadgeDark = Color(hex: 0x968316)
    static let learnBadgeLight = Color(hex: 0xEFC340)
    static let learnCalloutDark = Color(hex: 0x383A40)
    static let penaltyBackgroundLight = Color(hex: 0xFFFEFC)
    static let penaltyStemDark = Color.white.opacity(0.6)
    static let rewardsBackground = Color(hex: 0x0D0D0D)
    static let claimRing = Color(hex: 0xF6D66C)
    static let claimStatus = Color(hex: 0x858585)
    static let lightFill06 = Color(hex: 0xF5F8FF).opacity(0.06)
    static let white00 = Color.white.opacity(0)
    static let white04 = Color.white.opacity(0.04)
    static let white05 = Color.white.opacity(0.05)
    static let white0625 = Color.white.opacity(0.0625)
    static let white08 = Color.white.opacity(0.08)
    static let white12 = Color.white.opacity(0.12)
    static let white30 = Color.white.opacity(0.3)
    static let white55 = Color.white.opacity(0.55)
    static let black02 = Color.black.opacity(0.02)
    static let black05 = Color.black.opacity(0.05)
    static let coinShadow = Color.gray.opacity(0.27)
    static let rewardsGradientPurple = Color(hex: 0xC73BF2)

    /// rnbw-membership/tierVisuals.ts tier badge, progress, text, and glow colors.
    enum Tier {
      static let silverBadgeDark: [Color] = [Color(hex: 0xD6D6D6), Color(hex: 0x828282)]
      static let silverBadgeLight: [Color] = [Color(hex: 0xEFEFEF), Color(hex: 0xCDCDCD)]
      static let silverProgress: [Color] = [silverBadgeLight[0], Color(hex: 0xA2A2A2)]
      static let goldProgress: [Color] = [Color(hex: 0xFAD96A), Color(hex: 0xE7B114)]
      static let diamondDark: [Color] = [Color(hex: 0xD5DCE3), Color(hex: 0x9AA7B0)]
      static let diamondLight: [Color] = [Color(hex: 0xECF2F8), Color(hex: 0xC8D1D7)]
      static let black: [Color] = [Color(hex: 0x444444), .black]
      // tierVisuals.ts:229-231: expo-linear-gradient resolves these hex stops in sRGB.
      static let basicBadge: [Color] = [
        Color(.sRGB, red: 43 / 255, green: 128 / 255, blue: 244 / 255),
        Color(.sRGB, red: 22 / 255, green: 97 / 255, blue: 201 / 255),
      ]
      static let basicProgress: [Color] = [Color(hex: 0x2B80F4), Color(hex: 0x1F6FDC)]
      static let blackRainbow: [Color] = [Color(hex: 0xA78BFF), Color(hex: 0x8AD7FF), Color(hex: 0x70D59E), Color(hex: 0xFADA5D), Color(hex: 0xFF9C92), Color(hex: 0xFBAFD0)]
      static let silverBackgroundDark = Color(hex: 0xCFCFCF)
      static let silverBackgroundLight = Color(hex: 0xE6E6E6)
      static let diamondBackgroundDark = Color(hex: 0x42D2EB)
      static let diamondBackgroundLight = Color(hex: 0xD1E9F0)
      static let silverTextDark: [Color] = [Color(hex: 0x111111), Color(hex: 0x585858)]
      static let silverTextLight: [Color] = [Color(hex: 0x313131), Color(hex: 0x888888)]
      static let diamondTextDark: [Color] = [Color(hex: 0x314145), Color(hex: 0x1D5D67)]
      static let diamondTextLight: [Color] = [Color(hex: 0x424749), Color(hex: 0x7CADB4)]
      static let silverBorder = Color(hex: 0xEBEBEB)
      static let goldBorder = Color(hex: 0xFFF4CC)
      static let basicBorder = Color(.sRGB, red: 105 / 255, green: 168 / 255, blue: 1)
      static let silverGlowDark = Color(hex: 0xB2B2B2)
      static let silverGlowLight = Color(hex: 0xD9D9D9)
      static let goldGlowDark = Color(hex: 0xFFDD20)
      static let progressTrackDark = Color(hex: 0x242529)
      static let goldGlowLight = Color(hex: 0xFCDE76)
      static let progressMarkerLight = Color(hex: 0xE3E3E3)
      static let basicProgressShadow = Color(hex: 0x2A99FA).opacity(0.5)
    }
  }
}
