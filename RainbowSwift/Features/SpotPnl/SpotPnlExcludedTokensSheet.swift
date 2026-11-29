// Port of src/features/spot-pnl/ui/SpotPnlExcludedTokensSheet.tsx
import SwiftUI

struct SpotPnlExcludedTokensSheet: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.panModalBottomInset) private var bottomInset
  var body: some View {
    VStack(alignment: .leading, spacing: 36) {
      RText("\u{100174}", .heading26, weight: .heavy, token: .labelSecondary)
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
        .fill(colorScheme == .dark ? RColor.cashGrabberP3Dark : RColor.cashGrabberP3Light)
        .frame(width: 36, height: 5)
        .padding(.top, 14)
        .accessibilityHidden(true)
    }
    .padding(.bottom, max(bottomInset, 8))
    .frame(maxHeight: .infinity, alignment: .bottom)
  }
}
