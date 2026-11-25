// Port of src/features/rnbw-rewards/screens/rnbw-rewards-estimate-sheet/RnbwRewardsEstimateSheet.tsx
// Panel: horizontal 48, vertical 64 → hero coin 80, bottom 24
//   → title 30 heavy → gap 20 → description 17/150% semibold + estimated amount heavy.
// Gradient: blue, mint, orange, yellow; opacity .15, radius 180, blur 35, top 130.
import SwiftUI

struct RewardsEstimateSheet: View {
  let estimatedAmount: String

  var body: some View {
    VStack(spacing: 20) {
      RText("Earning Rewards", .heading30, weight: .heavy, align: .center)
      (Text("This transaction will earn approximately ")
        .foregroundColor(RColor.labelSecondary)
       + Text("~\(estimatedAmount) RNBW")
        .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
        .foregroundColor(RColor.label))
      .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
      .tracking(0.37)
      .multilineTextAlignment(.center)
      .modifier(CapsizeTrim(size: 17, lineHeight: 25.5))
    }
    .padding(.vertical, 64)
    .padding(.horizontal, 48)
    .frame(maxWidth: .infinity)
  }
}
