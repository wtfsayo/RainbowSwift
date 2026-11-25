// Port of src/features/rnbw-rewards/screens/rnbw-rewards-screen/RnbwRewardsScreen.tsx
// Rewards screen: dark #0D0D0D → navbar “Rewards” → overview
//   overview: coin 108 at top 24 → balance gap 16 → claim gap 24
//   → earn card height 188, radius 32, horizontal inset 20, bottom 32.
// Claim panel: top 36, horizontal 24, bottom 20; title 20 → gap 36
//   → coin 80 → gap 16 → balance 44 / token 17 gap 12 → hold button.
import SwiftUI

struct RewardsScreen: View {
  @Environment(AppModel.self) private var app
  @State private var store = RewardsStore()
  @State private var showClaim = false

  var body: some View {
    VStack(spacing: 0) {
      RText("Rewards", .body17, weight: .bold)
        .frame(height: 44)
      if let balance = store.balance {
        ScrollView {
          VStack(spacing: 0) {
            Color.clear.frame(height: 152)
            VStack(spacing: 24) {
              VStack(spacing: 16) {
                RText(AmountFormatting.nativeDisplay(Decimal(string: balance.claimableValueInCurrency) ?? 0), .heading54,
                      color: balance.hasClaimableRewards ? RColor.label : RColor.labelSecondary, align: .center)
                RText("\(balance.tokenAmount) RNBW", .body17, weight: .bold,
                      color: balance.hasClaimableRewards ? RColor.label : RColor.labelSecondary, align: .center)
              }
              if balance.hasClaimableRewards {
                Button("Hold to Claim") { showClaim = true }
                  .font(RainbowType.body17Semibold.font)
                  .foregroundStyle(.black)
                  .frame(maxWidth: .infinity, minHeight: 56)
                  .background(.white, in: Capsule())
                  .buttonStyle(.pressAnimation(scaleTo: 0.96))
              }
            }
            Spacer(minLength: 80)
            VStack(spacing: 20) {
              RText("Earn Rewards", .heading26, weight: .heavy, align: .center)
              RText("Earn $RNBW by swapping tokens. More ways to earn coming soon.",
                    RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .semibold),
                    color: RColor.labelSecondary, align: .center)
            }
            .padding(.horizontal, 36)
            .frame(maxWidth: .infinity)
            .frame(height: 188)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 32))
            .overlay(RoundedRectangle(cornerRadius: 32).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .padding(.bottom, 32)
          }
          .padding(.horizontal, 20)
        }
        .refreshable { await load() }
      } else if store.isLoading {
        Spacer()
        ProgressView()
        Spacer()
      } else if store.error != nil {
        Spacer()
        Button("Try Again") { Task { await load() } }
        Spacer()
      } else {
        Spacer()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(hex: 0x0D0D0D).ignoresSafeArea())
    .task(id: app.account?.address) { await load() }
    .sheet(isPresented: $showClaim) {
      if let balance = store.balance { RewardsClaimSheet(balance: balance) }
    }
  }

  private func load() async {
    guard let address = app.account?.address else { return }
    await store.load(address: address, currency: NativeCurrency.selected.code)
  }
}

struct RewardsClaimSheet: View {
  let balance: RewardsBalance
  @State private var showUnavailable = false

  var body: some View {
    VStack(spacing: 36) {
      RText("Claim $RNBW", .title20, weight: .heavy, align: .center)
      VStack(spacing: 16) {
        Color.clear.frame(width: 80, height: 80)
        VStack(spacing: 12) {
          RText(AmountFormatting.nativeDisplay(Decimal(string: balance.claimableValueInCurrency) ?? 0), .heading44, weight: .heavy, align: .center)
          RText("\(balance.tokenAmount) RNBW", .body17, weight: .bold, color: RColor.labelTertiary, align: .center)
        }
      }
      Button("Hold to Claim") { showUnavailable = true }
        .font(RainbowType.body17Semibold.font)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(RColor.fill, in: Capsule())
        .buttonStyle(.pressAnimation(scaleTo: 0.96))
    }
    .padding(.top, 36)
    .padding(.bottom, 20)
    .padding(.horizontal, 24)
    .alert("Error Claiming Rewards", isPresented: $showUnavailable) {
      Button("OK", role: .cancel) { }
    } message: {
      Text("Claiming on Base is unavailable.")
    }
  }
}
