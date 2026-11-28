// Port of src/features/rnbw-rewards/screens/rnbw-rewards-estimate-sheet/RnbwRewardsEstimateSheet.tsx
// Panel: horizontal 48, vertical 64 → hero coin 80, bottom 24
//   → title 30 heavy → gap 20 → description 17/150% semibold + estimated amount heavy.
// Gradient: blue, mint, orange, yellow; opacity .15, radius 180, blur 35, top 130.
import SwiftUI

struct RewardsEstimateSheet: View {
  let estimatedAmount: String

  var body: some View {
    VStack(spacing: 20) {
      Image("RnbwCoin").resizable().frame(width: 80, height: 80).padding(.bottom, 4)
      RText(L.t("rnbw_rewards_estimate_sheet.earning_rewards"), .heading30, weight: .heavy, align: .center)
      (Text(L.t("rnbw_rewards_estimate_sheet.this_transaction_will_earn"))
        .foregroundColor(RForeground.labelSecondary.resolve(mode: .dark))
       + Text("~\(estimatedAmount) RNBW")
        .font(.custom(RainbowWeight.heavy.rawValue, size: 17))
        .foregroundColor(RForeground.label.resolve(mode: .dark)))
      .font(.custom(RainbowWeight.semibold.rawValue, size: 17))
      .tracking(0.37)
      .multilineTextAlignment(.center)
      .modifier(CapsizeTrim(size: 17, lineHeight: 25.5))
    }
    .rainbowColorMode(.dark)
    .padding(.vertical, 64)
    .padding(.horizontal, 48)
    .frame(maxWidth: .infinity)
    .background {
      GeometryReader { geometry in
        ZStack(alignment: .topLeading) {
          RoundedRectangle(cornerRadius: 180)
            .fill(LinearGradient(stops: [
              .init(color: RColor.Gradients.rnbwAirdropSummary[0], location: 0.11),
              .init(color: RColor.Gradients.rnbwAirdropSummary[1], location: 0.4),
              .init(color: RColor.Gradients.rnbwAirdropSummary[2], location: 0.64),
              .init(color: RColor.Gradients.rnbwAirdropSummary[3], location: 0.9)
            ], startPoint: .leading, endPoint: .trailing))
            .frame(width: geometry.size.width + 70, height: 250)
            .opacity(0.15).blur(radius: 35).offset(x: -35, y: 130)
          coin(size: 152, rotation: 11.11, opacity: 0.7, blur: 2).offset(x: -65, y: -51)
          coin(size: 101, rotation: 11.11, opacity: 0.7, blur: 1.5).offset(x: geometry.size.width - 114, y: -40)
          coin(size: 63, rotation: 11.11, opacity: 0.8, blur: 2).offset(x: -30, y: 150)
          coin(size: 155, rotation: -15.22, opacity: 0.6, blur: 2.5).offset(x: geometry.size.width - 125, y: geometry.size.height - 75)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
      }
      .clipped()
    }
  }

  private func coin(size: CGFloat, rotation: Double, opacity: Double, blur: CGFloat) -> some View {
    Image("RnbwCoin").resizable().frame(width: size, height: size)
      .rotationEffect(.degrees(rotation)).opacity(opacity).blur(radius: blur)
  }
}
