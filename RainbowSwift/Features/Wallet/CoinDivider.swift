// Port of src/components/coin-divider/CoinDivider.js
// CoinDivider: 41pt row, padding top 4 / right 19 / bottom 5
// ├── OpenButton: horizontal inset 17, 30pt high, radius 15, blueGreyDark @ 0.06
// │   └── All / Less, 15pt bold, blueGreyDark @ 0.6; caret 8×18, spring 320/24
// └── AssetsValue: 30pt high, 15pt medium, blueGreyDark @ 0.6
// SmallBalancesWrapper: marginTop 13, each coin row 59pt.
import SwiftUI

struct CoinDivider: View {
  let balance: Decimal
  let hasSmallBalances: Bool
  @Binding var isOpen: Bool

  var body: some View {
    HStack {
      if hasSmallBalances {
        Button {
          withAnimation(.interpolatingSpring(stiffness: 320, damping: 24)) { isOpen.toggle() }
        } label: {
          HStack(spacing: 6) {
            Text(isOpen ? "Less" : "All")
              .font(.custom(RainbowWeight.bold.rawValue, size: 15))
              .tracking(0.3)
            Image("CoinDividerArrow")
              .renderingMode(.template)
              .frame(width: 8, height: 18)
              .rotationEffect(.degrees(isOpen ? -90 : 0))
              .offset(x: isOpen ? 5 : 0, y: isOpen ? 1.25 : 0)
          }
          .foregroundStyle(RColor.secondary60)
          .padding(.leading, 10)
          .padding(.trailing, isOpen ? 15 : 10)
          .frame(height: 30)
          .background(RColor.Legacy.sky.opacity(0.06), in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.pressAnimation(scaleTo: 0.9))
        .padding(.leading, 17)
        .accessibilityLabel(isOpen ? "Show fewer assets" : "Show all assets")
      }
      Spacer()
      if isOpen && hasSmallBalances {
        Text(AmountFormatting.nativeDisplayUSD(balance))
          .font(.custom(RainbowWeight.medium.rawValue, size: 15))
          .tracking(0.6)
          .foregroundStyle(RColor.secondary60)
          .padding(.bottom, 1)
      }
    }
    .padding(.top, 4)
    .padding(.trailing, 19)
    .padding(.bottom, 5)
    .frame(height: 41)
  }
}
