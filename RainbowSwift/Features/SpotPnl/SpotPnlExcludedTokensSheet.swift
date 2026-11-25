// Port of src/features/spot-pnl/ui/SpotPnlExcludedTokensSheet.tsx
// PanelSheet (radius 38, inner border 1, horizontal inset 8, dark #191A1C)
// ├── handle (36 x 5, top 14, #F5F8FF at 30%)
// └── VStack (gap 36, horizontal 32, top 36, bottom 40)
//     ├── info.circle SF Symbol (26pt heavy, labelSecondary)
//     └── excluded tokens explanation (17pt/22.95pt bold, labelSecondary)
import SwiftUI

struct SpotPnlExcludedTokensSheet: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 36) {
      Image(systemName: "info.circle")
        .font(.system(size: 26, weight: .heavy))
        .foregroundStyle(RColor.labelSecondary)
      RText(
        "Tokens you received, like transfers from another wallet, airdrops, or rewards, aren’t counted in your profit and loss. They have no buy price to compare against.",
        RainbowType(size: 17, lineHeight: 22.95, tracking: 0.37, weight: .bold),
        color: RColor.labelSecondary
      )
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 32)
    .padding(.top, 36)
    .padding(.bottom, 40)
    .background(Color(hex: 0x191A1C), in: RoundedRectangle(cornerRadius: 38, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 38, style: .continuous)
        .strokeBorder(RColor.separatorSecondary, lineWidth: 1)
    }
    .padding(.horizontal, 8)
    .overlay(alignment: .top) {
      Capsule()
        .fill(Color(hex: 0xF5F8FF).opacity(0.3))
        .frame(width: 36, height: 5)
        .padding(.top, 14)
        .accessibilityHidden(true)
    }
  }
}
