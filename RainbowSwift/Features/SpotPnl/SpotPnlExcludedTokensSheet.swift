// Port of src/features/spot-pnl/ui/SpotPnlExcludedTokensSheet.tsx
// PanelSheet (radius 38, inner border 1, horizontal inset 8, PANEL_BACKGROUND_DARK #191A1C / PANEL_BACKGROUND_LIGHT white)
// ├── handle (36 x 5, top 14, DEFAULT_HANDLE_COLOR_DARK #F5F8FF at 30% / DEFAULT_HANDLE_COLOR_LIGHT #3B4253 at 30%)
// └── VStack (gap 36, horizontal 32, top 36, bottom 40)
//     ├── info.circle SF Symbol (26pt heavy, labelSecondary)
//     └── excluded tokens explanation (17pt/22.95pt bold, labelSecondary)
import SwiftUI

struct SpotPnlExcludedTokensSheet: View {
  @Environment(\.colorScheme) private var colorScheme
  var body: some View {
    VStack(alignment: .leading, spacing: 36) {
      Image(systemName: "info.circle")
        .font(.system(size: 26, weight: .heavy))
        .foregroundStyle(RColor.labelSecondary)
      RText(
        "Tokens you received, like transfers from another wallet, airdrops, or rewards, aren’t counted in your profit and loss. They have no buy price to compare against.",
        RainbowType(size: 17, lineHeight: 22.95, tracking: 0.37, weight: .bold),
        resolvedColor: { [self] mode, contextAccent in RForeground.labelSecondary.resolve(mode: mode, accent: contextAccent) }
      )
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 32)
    .padding(.top, 36)
    .padding(.bottom, 40)
    .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 38, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 38, style: .continuous)
        .strokeBorder(RColor.separatorSecondary, lineWidth: 1)
    }
    .padding(.horizontal, 8)
    .overlay(alignment: .top) {
      Capsule()
        .fill(colorScheme == .dark ? Color(hex: 0xF5F8FF).opacity(0.3) : Color(hex: 0x3B4253).opacity(0.3))
        .frame(width: 36, height: 5)
        .padding(.top, 14)
        .accessibilityHidden(true)
    }
  }
}
