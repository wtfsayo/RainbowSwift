// Port of src/features/rnbw-airdrop/screens/rnbw-airdrop-screen/RnbwAirdropScreen.tsx
import SwiftUI

struct RnbwAirdropScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.panModalTopInset) private var topInset
  @Environment(\.panModalBottomInset) private var bottomInset
  @AppStorage(.nativeCurrency) private var currencyCode: String
  private var currency: NativeCurrency { NativeCurrency.all.first { $0.code == currencyCode } ?? .usd }
  @State private var balance: RnbwAirdropResponse.Result?
  @State private var preparing = false
  @State private var claiming = false
  @State private var claimed = false
  @State private var longerThanUsual = false
  @State private var claimLabelIndex = 0
  @State private var claimFinished = false
  @State private var claimExiting = false
  @State private var showClaimError = false
  @State private var spinning = false

  var body: some View {
    GeometryReader { geometry in
      let claimedCoinTop: CGFloat = 246
      let claimedCoinSize: CGFloat = 108
      let sceneHeight = max(0, geometry.size.height - topInset - bottomInset)
      ZStack(alignment: .top) {
        Capsule().fill(RColor.cashGrabberP3Dark).frame(width: 36, height: 5).padding(.top, 6)
        ZStack(alignment: .bottomTrailing) {
          Image("RnbwCoin").resizable().scaledToFit()
          if claimed {
            Image(systemName: "checkmark").font(.system(size: 20, weight: .heavy))
              .foregroundStyle(.white).frame(width: 36, height: 36)
              .background(RColor.Rewards.successBadge, in: Circle())
              .overlay(Circle().strokeBorder(RColor.Rnbw.white12, lineWidth: 2))
              .transition(.scale.combined(with: .opacity))
          }
        }
        .frame(width: claimed ? claimedCoinSize : (claiming ? 90 : 160), height: claimed ? claimedCoinSize : (claiming ? 90 : 160))
        .padding(.top, claimed ? claimedCoinTop : (claiming ? 262 : 75))
        .animation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 1).delay(0.1), value: claiming)
        .animation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 1).delay(0.1), value: claimed)
        if claimed {
          VStack(spacing: 24) {
            RText(L.t("rnbw_rewards.airdrop_claim_finished.airdrop_claimed"),
                  RainbowType(size: 30, lineHeight: 36, tracking: 0, weight: .heavy), weight: .heavy, align: .center)
            (Text(L.t("rnbw_rewards.airdrop_claim_finished.you_claimed"))
              .foregroundColor(RColor.labelTertiary) +
             Text(" \(tokenAmount(balance?.airdropped.amountInDecimal ?? "0")) RNBW")
              .foregroundColor(RColor.label).bold())
              .font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.center)
          }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, claimedCoinTop + claimedCoinSize + 20)
            .transition(.opacity.combined(with: .offset(y: -24)).combined(with: .scale(scale: 0.96)))
          VStack {
            Spacer()
            Button { dismiss() } label: {
              RText(L.t("button.done"), .heading22, weight: .heavy)
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(RColor.Rnbw.lightFill06, in: Capsule())
                .overlay(Capsule().strokeBorder(RColor.separatorTertiary, lineWidth: 1))
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          }.padding(.horizontal, 42).padding(.bottom, 24).frame(height: sceneHeight)
        } else if claiming {
          Circle().trim(from: 0, to: 0.72).stroke(RColor.Rnbw.claimRing, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .frame(width: 112, height: 112).rotationEffect(.degrees(spinning ? 360 : 0))
            .padding(.top, 251)
            .onAppear {
              withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { spinning = true }
            }
          VStack(spacing: 0) {
            RText(claimExiting ? " " : (claimLabelIndex == 0 ? L.t("rnbw_rewards.loading_labels.claiming_airdrop") : L.t("rnbw_rewards.loading_labels.submitting_transaction")),
                  .title20, weight: .heavy, color: RColor.Rnbw.claimStatus, align: .center)
              .id(claimLabelIndex).transition(.opacity.combined(with: .offset(y: -24)).combined(with: .scale(scale: 0.96)))
            Spacer()
            if longerThanUsual {
              HStack(spacing: 12) {
                RText("􀐫", RainbowType(size: 21, lineHeight: 25, tracking: 0, weight: .bold), weight: .bold, token: .labelQuaternary)
                RText(L.t("rnbw_rewards.longer_than_usual"),
                      RainbowType(size: 15, lineHeight: 20.25, tracking: 0, weight: .bold), weight: .bold, token: .labelQuaternary)
              }.padding(24).frame(maxWidth: .infinity).frame(height: 100)
                .background(RColor.ethereumBrand.opacity(0.06), in: RoundedRectangle(cornerRadius: 32))
                .transition(.opacity)
            }
          }.padding(.horizontal, 24).padding(.top, 384).padding(.bottom, 32).frame(height: sceneHeight)
            .task {
              claimLabelIndex = 0
              // RN ActionStatusScene.tsx:13-14,33-44 cycles labels and delays exit.
              while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { break }
                if claimLabelIndex > 0 && claimFinished {
                  try? await Task.sleep(for: .milliseconds(500))
                  break
                }
                withAnimation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 1)) {
                  claimLabelIndex = 1
                }
              }
            }
        } else {
          VStack(spacing: 16) {
            RText(L.t("rnbw_rewards.claim.your_airdrop").uppercased(), .heading22, weight: .heavy, token: .labelQuaternary, align: .center)
            RText(AmountFormatting.nativeDisplay(Decimal(string: balance?.available.value ?? "0") ?? 0, currency: currency), .heading64, weight: .heavy, align: .center)
            RText("\(tokenAmount(balance?.available.amountInDecimal ?? "0")) RNBW", .title20, weight: .bold,
                  token: (balance?.available.amountInDecimal ?? "0") == "0" ? .labelQuaternary : .label, align: .center)
          }.frame(maxWidth: .infinity).padding(.top, 267)
          VStack(spacing: 24) {
            Spacer()
            RText(L.t("rnbw_rewards.claim.your_airdrop_description"),
                  RainbowType(size: 17, lineHeight: 25.5, tracking: 0.37, weight: .semibold),
                  color: RColor.Rewards.introText, align: .center)
            DelegationHoldToActivateButton(backgroundColor: .white, disabledBackgroundColor: RColor.Rnbw.white30,
              disabled: false,
              isProcessing: preparing, label: L.t("button.hold_to_authorize.hold_to_claim"),
              processingLabel: L.t("button.hold_to_authorize.claiming"), showBiometryIcon: false,
              height: 51, textColor: .black, progressColor: .black) {
                Task { await claim() }
              }.frame(width: 260)
          }.padding(.horizontal, 40).padding(.bottom, 32).frame(height: sceneHeight)
        }
      }
      .padding(.top, topInset)
      .padding(.bottom, bottomInset)
      .background(RColor.Rnbw.rewardsBackground.ignoresSafeArea())
    }
    .rainbowColorMode(.dark)
    .accessibilityIdentifier("rnbw-airdrop-screen")
    .alert(L.t("rnbw_rewards.claim.claim_failed_title"), isPresented: $showClaimError) {
      Button("OK", role: .cancel) { }
    } message: {
      Text(L.t("rnbw_rewards.claim.claim_failed_message"))
    }
    .task(id: model.account?.address) {
      guard let address = model.account?.address else { return }
      if let response = try? await RnbwClient().airdrop(address: address, currency: NativeCurrency.selected.code),
         model.account?.address == address { balance = response }
    }
  }

  @MainActor private func claim() async {
    guard !preparing, !claiming, let address = model.account?.address else { return }
    if model.account?.ledgerDeviceID == nil { preparing = true }
    var claimStarted: Date?
    var warning: Task<Void, Never>?
    defer { warning?.cancel(); claiming = false }
    do {
      let signature = try await RnbwAirdropClaim.sign(address: address, message: {
        preparing = true
        return balance?.message ?? ""
      }, ledger: model.account?.ledgerDeviceID != nil)
      guard model.account?.address.lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
      preparing = false
      claiming = true
      claimStarted = Date()
      claimFinished = false
      claimExiting = false
      spinning = false
      longerThanUsual = false
      warning = Task { @MainActor in
        // RN AirdropClaimingScene.tsx:17,55-58 shows the warning after ten seconds.
        try? await Task.sleep(for: .seconds(10))
        if !Task.isCancelled { longerThanUsual = true }
      }
      try await RnbwAirdropClaim.submit(address: address, signature: signature, currency: NativeCurrency.selected.code)
      // claimAirdrop.ts:87-90 awaits the balance refresh before reporting success.
      balance = try await RnbwClient().airdrop(address: address, currency: NativeCurrency.selected.code)
      if let claimStarted { await finishClaimAnimation(started: claimStarted) }
      withAnimation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 1)) { claimed = true }
      await model.assetStore.refresh(account: { model.account })
      Task {
        // RN claimAirdrop.ts:109 refreshes assets again after five seconds.
        try? await Task.sleep(for: .seconds(5))
        await model.assetStore.refresh(account: { model.account })
      }
    } catch {
      preparing = false
      if let claimStarted { await finishClaimAnimation(started: claimStarted) }
      showClaimError = true
    }
  }

  @MainActor private func finishClaimAnimation(started: Date) async {
    claimFinished = true
    let elapsed = Date().timeIntervalSince(started)
    let nextTick = max(4, (floor(elapsed / 2) + 1) * 2)
    // RN ActionStatusScene.tsx:33-44 waits for the label cycle and exit animation.
    try? await Task.sleep(for: .seconds(max(0, nextTick - elapsed)))
    withAnimation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 1)) {
      claimExiting = true
    }
    try? await Task.sleep(for: .milliseconds(500))
  }

  private func tokenAmount(_ value: String) -> String {
    guard let amount = Decimal(string: value) else { return value }
    if value == "0" { return "0" }
    if amount == 0 { return "< 0.01" }
    return RnbwFormatting.amount(amount)
  }
}
