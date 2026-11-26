// Port of src/features/rnbw-airdrop/screens/rnbw-airdrop-screen/RnbwAirdropScreen.tsx
// Dark #0D0D0D, handle top safe-area + 6; hero coin 160 at y 75;
// prompt starts 32 below coin: 22 heavy label, gap 16, 64 heavy value,
// 20 bold amount. Bottom description 17/150%, gap 24, button 260×51,
// radius 26, horizontal inset 40, bottom inset 32 plus safe area.
import SwiftUI

struct RnbwAirdropScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var balance: RnbwAirdropResponse.Result?
  @State private var error: String?

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .top) {
        Color(hex: 0x0D0D0D).ignoresSafeArea()
        Capsule().fill(Color(hex: 0xF5F8FF).opacity(0.3)).frame(width: 36, height: 5).padding(.top, 6)
        Image("RnbwCoin").resizable().scaledToFit().frame(width: 160, height: 160).padding(.top, 75)
        VStack(spacing: 16) {
          RText(L.t("rnbw_rewards.claim.your_airdrop").uppercased(), .heading22, weight: .heavy, token: .labelQuaternary, align: .center)
          if let balance {
            RText(AmountFormatting.nativeDisplay(Decimal(string: balance.available.value) ?? 0), .heading64, weight: .heavy, align: .center)
            RText("\(tokenAmount(balance.available.amountInDecimal)) RNBW", .title20, weight: .bold,
                  token: balance.available.amountInDecimal == "0" ? .labelQuaternary : .label, align: .center)
          } else if let error {
            RText(error, .caption13, color: RColor.negative, align: .center)
          } else { ProgressView() }
        }.frame(maxWidth: .infinity).padding(.top, 267)
        VStack(spacing: 24) {
          Spacer()
          RText(L.t("rnbw_rewards.claim.your_airdrop_description"),
                RainbowType(size: 17, lineHeight: 25.5, tracking: 0.37, weight: .semibold),
                color: Color(hex: 0x989A9E), align: .center)
          RText("Claim unavailable", .heading22, weight: .black, color: .black)
            .frame(width: 260, height: 51).background(Color.white.opacity(0.3), in: Capsule())
          Button("Close") { dismiss() }.foregroundStyle(RColor.labelSecondary)
        }.padding(.horizontal, 40).padding(.bottom, 32).frame(height: geometry.size.height)
      }
    }
    .rainbowColorMode(.dark)
    .task(id: model.account?.address) {
      guard let address = model.account?.address else { return }
      do {
        let response: RnbwAirdropResponse = try await PlatformClient().get("/rewards/GetAirdropBalance", query: [
          URLQueryItem(name: "walletAddress", value: address),
          URLQueryItem(name: "currency", value: NativeCurrency.selected.code),
        ])
        balance = response.result
      } catch { self.error = error.localizedDescription }
    }
  }

  private func tokenAmount(_ value: String) -> String {
    guard let amount = Decimal(string: value) else { return value }
    if amount == 0 { return "0" }
    if amount < Decimal(string: "0.01")! { return "<0.01" }
    return AmountFormatting.grouped(AmountFormatting.round(amount, places: 1), fractionDigits: 1)
  }
}
