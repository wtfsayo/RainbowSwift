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
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var floating = false
  @State private var showClaim = false

  var body: some View {
    VStack(spacing: 0) {
      RText("Rewards", .body17, weight: .bold)
        .frame(height: 44)
      if let balance = store.balance {
        ScrollView {
          VStack(spacing: 0) {
            Image("RnbwCoin").resizable().frame(width: 108, height: 108)
              .padding(.top, 24).padding(.bottom, 20)
            VStack(spacing: 24) {
              VStack(spacing: 16) {
                RText(AmountFormatting.nativeDisplay(Decimal(string: balance.claimableValueInCurrency) ?? 0), .heading54,
                      token: balance.hasClaimableRewards ? .label : .labelSecondary, align: .center)
                RText("\(balance.tokenAmount) RNBW", .body17, weight: .bold,
                      token: balance.hasClaimableRewards ? .label : .labelSecondary, align: .center)
              }
              if balance.hasClaimableRewards {
                Button(L.t("button.hold_to_authorize.hold_to_claim")) { showClaim = true }
                  .font(RainbowType.body17Semibold.font)
                  .foregroundStyle(.black)
                  .frame(maxWidth: .infinity, minHeight: 56)
                  .background(.white, in: Capsule())
                  .buttonStyle(.pressAnimation(scaleTo: 0.96))
              }
            }
            Spacer(minLength: 80)
            VStack(spacing: 20) {
              RText(L.t("rnbw_rewards.how_to_earn.earn_rewards"), .heading26, weight: .heavy, align: .center)
              RText(L.t("rnbw_rewards.how_to_earn.description"),
                    RainbowType(size: 17, lineHeight: 23, tracking: 0.37, weight: .semibold),
                    token: .labelSecondary, align: .center)
            }
            .padding(.top, 56)
            .padding(.horizontal, 36)
            .frame(maxWidth: .infinity)
            .frame(height: 188)
            .background {
              RoundedRectangle(cornerRadius: 32)
                .fill(Color.white.opacity(0.04))
                .overlay {
                  LinearGradient(colors: [Color(hex: 0xC73BF2), Color(hex: 0x40F5CC), Color(hex: 0x3887F2), Color(hex: 0xFFE636)],
                                 startPoint: .leading, endPoint: .trailing)
                    .blur(radius: 40).opacity(0.35).offset(y: 100)
                    .clipShape(RoundedRectangle(cornerRadius: 32))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 32).stroke(Color.white.opacity(0.08), lineWidth: 1))
            .overlay(alignment: .top) {
              HStack(spacing: 0) {
                rewardArt("Eth", size: 36).padding(.trailing, -6)
                rewardArt("Usdc", size: 48).padding(.trailing, -10)
                rewardArt("Bridge", size: 64).zIndex(2)
                rewardArt("Base", size: 48).padding(.leading, -10).zIndex(1)
                rewardArt("Btc", size: 36).padding(.leading, -6)
              }.offset(y: -32).allowsHitTesting(false)
            }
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
    .rainbowColorMode(.dark)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      GeometryReader { geometry in
        ZStack(alignment: .topLeading) {
          Color(hex: 0x0D0D0D)
          ambientCoin(left: -67, top: 388, size: 108, opacity: 0.8, blur: 2, x: -16, y: 18, duration: 22, width: geometry.size.width)
          ambientCoin(left: -30, top: 236, size: 66, opacity: 0.8, blur: 1, x: 14, y: 18, duration: 16, width: geometry.size.width)
          ambientCoin(left: 63, top: -30, size: 86, opacity: 0.8, blur: 2, x: 16, y: -18, duration: 14, width: geometry.size.width)
          ambientCoin(left: 348, top: 126, size: 74, opacity: 0.9, blur: 1.5, x: -18, y: 15, duration: 18, width: geometry.size.width)
          ambientCoin(left: 300, top: 271, size: 42, opacity: 1, blur: 1, x: -16, y: -16, duration: 20, width: geometry.size.width)
          ambientCoin(left: 333, top: 408, size: 90, opacity: 0.7, blur: 2, x: 18, y: -15, duration: 15, width: geometry.size.width)
        }.clipped().ignoresSafeArea().allowsHitTesting(false)
      }
    }
    .onAppear { floating = true }
    .task(id: app.account?.address) { await load() }
    .sheet(isPresented: $showClaim, onDismiss: { Task { await load() } }) {
      if let balance = store.balance { RewardsClaimSheet(balance: balance) }
    }
  }

  private func load() async {
    guard let address = app.account?.address else { return }
    await store.load(address: address, currency: NativeCurrency.selected.code)
  }

  private func rewardArt(_ name: String, size: CGFloat) -> some View {
    Image("RewardsMethod\(name)").resizable().frame(width: size, height: size)
  }

  private func ambientCoin(left: CGFloat, top: CGFloat, size: CGFloat, opacity: Double, blur: CGFloat,
                           x: CGFloat, y: CGFloat, duration: Double, width: CGFloat) -> some View {
    let scale = width / 393
    return Image("RnbwCoin").resizable()
      .frame(width: size * scale, height: size * scale)
      .opacity(opacity).blur(radius: blur)
      .offset(x: left * scale + (floating && !reduceMotion ? x : 0),
              y: top * scale + (floating && !reduceMotion ? y : 0))
      .animation(reduceMotion ? nil : .easeInOut(duration: duration).repeatForever(autoreverses: true), value: floating)
  }
}

struct RewardsClaimSheet: View {
  let balance: RewardsBalance
  @Environment(AppModel.self) private var app
  @Environment(\.dismiss) private var dismiss
  @State private var isProcessing = false
  @State private var showError = false

  var body: some View {
    VStack(spacing: 36) {
      RText(L.t("rnbw_rewards.claim.claim_title"), .title20, weight: .heavy, align: .center)
      VStack(spacing: 16) {
        Image("RnbwCoin").resizable().frame(width: 80, height: 80)
        VStack(spacing: 12) {
          RText(AmountFormatting.nativeDisplay(Decimal(string: balance.claimableValueInCurrency) ?? 0), .heading44, weight: .heavy, align: .center)
          RText("\(balance.tokenAmount) RNBW", .body17, weight: .bold, token: .labelTertiary, align: .center)
        }
      }
      DelegationHoldToActivateButton(backgroundColor: .clear, disabledBackgroundColor: .clear,
        disabled: app.account?.isReadOnly != false, disableShimmerAnimation: true, isProcessing: isProcessing,
        label: L.t("button.hold_to_authorize.hold_to_claim"),
        processingLabel: L.t("button.hold_to_authorize.claiming"), showBiometryIcon: true,
        isHardwareWallet: app.account?.ledgerDeviceID != nil, height: 48,
        textColor: Color(hex: 0x6F4D0A), progressColor: Color(hex: 0xC49119)) {
          Task { await claim() }
        }
        .background {
          Capsule().fill(LinearGradient(colors: [Color(hex: 0xFFE380), Color(hex: 0xE3A700)],
                                        startPoint: .top, endPoint: .bottom))
            .overlay(Capsule().strokeBorder(Color(hex: 0xB5910D).opacity(0.15), lineWidth: 1))
        }
    }
    .padding(.top, 36)
    .padding(.bottom, 20)
    .padding(.horizontal, 24)
    .alert(L.t("rnbw_rewards.claim.claim_failed_title"), isPresented: $showError) {
      Button("OK", role: .cancel) { }
    } message: {
      Text(L.t("rnbw_rewards.claim.claim_failed_message"))
    }
  }

  @MainActor private func claim() async {
    guard !isProcessing, let address = app.account?.address, app.account?.isReadOnly == false else { return }
    isProcessing = true
    do {
      try await RewardsClaim.submit(address: address, currency: NativeCurrency.selected.code)
      await app.refreshUserAssets()
      Task {
        try? await Task.sleep(for: .seconds(5))
        await app.refreshUserAssets()
      }
      dismiss()
    } catch {
      isProcessing = false
      showError = true
    }
  }
}
