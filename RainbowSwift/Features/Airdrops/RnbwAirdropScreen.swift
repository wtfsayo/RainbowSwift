// Port of src/features/rnbw-airdrop/screens/rnbw-airdrop-screen/RnbwAirdropScreen.tsx
// Dark #0D0D0D, handle top safe-area + 6; hero coin 160 at y 75;
// prompt starts 32 below coin: 22 heavy label, gap 16, 64 heavy value,
// 20 bold amount. Bottom description 17/150%, gap 24, button 260×51,
// radius 26, horizontal inset 40, bottom inset 32 plus safe area.
import SwiftUI

struct RnbwAirdropScreen: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
      ZStack(alignment: .top) {
        Color(hex: 0x0D0D0D).ignoresSafeArea()
        Capsule().fill(Color(hex: 0xF5F8FF).opacity(0.3)).frame(width: 36, height: 5).padding(.top, 6)
        ZStack(alignment: .bottomTrailing) {
          Image("RnbwCoin").resizable().scaledToFit()
          if claimed {
            Image(systemName: "checkmark").font(.system(size: 20, weight: .heavy))
              .foregroundStyle(.white).frame(width: 36, height: 36)
              .background(Color(hex: 0x1F9E39), in: Circle())
              .overlay(Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 2))
              .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
          }
        }
        .frame(width: claimed ? 108 : (claiming ? 90 : 160), height: claimed ? 108 : (claiming ? 90 : 160))
        .padding(.top, claimed ? 246 : (claiming ? 262 : 75))
        .animation(reduceMotion ? nil : .timingCurve(0.2, 0.9, 0.2, 1, duration: 1).delay(0.1), value: claiming)
        .animation(reduceMotion ? nil : .timingCurve(0.2, 0.9, 0.2, 1, duration: 1).delay(0.1), value: claimed)
        if claimed {
          VStack(spacing: 24) {
            RText(L.t("rnbw_rewards.airdrop_claim_finished.airdrop_claimed"),
                  RainbowType(size: 30, lineHeight: 36, tracking: 0, weight: .heavy), weight: .heavy, align: .center)
            (Text(L.t("rnbw_rewards.airdrop_claim_finished.you_claimed"))
              .foregroundColor(RColor.labelTertiary) +
             Text(" \(tokenAmount(balance?.airdropped.amountInDecimal ?? "0")) RNBW")
              .foregroundColor(RColor.label).bold())
              .font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.center)
          }.frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.top, 374)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -24)).combined(with: .scale(scale: 0.96)))
          VStack {
            Spacer()
            Button { dismiss() } label: {
              RText(L.t("button.done"), .heading22, weight: .heavy)
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(Color(hex: 0xF5F8FF).opacity(0.06), in: Capsule())
                .overlay(Capsule().strokeBorder(RColor.separatorTertiary, lineWidth: 1))
            }.buttonStyle(.pressAnimation(scaleTo: 0.96))
          }.padding(.horizontal, 42).padding(.bottom, 24).frame(height: geometry.size.height)
        } else if claiming {
          Circle().trim(from: 0, to: 0.72).stroke(Color(hex: 0xF6D66C), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .frame(width: 112, height: 112).rotationEffect(.degrees(spinning && !reduceMotion ? 360 : 0))
            .padding(.top, 251)
            .onAppear {
              guard !reduceMotion else { return }
              withAnimation(.linear(duration: 1).repeatForever(autoreverses: false)) { spinning = true }
            }
          VStack(spacing: 0) {
            RText(claimExiting ? " " : (claimLabelIndex == 0 ? L.t("rnbw_rewards.loading_labels.claiming_airdrop") : L.t("rnbw_rewards.loading_labels.submitting_transaction")),
                  .title20, weight: .heavy, color: Color(hex: 0x858585), align: .center)
              .id(claimLabelIndex).transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -24)).combined(with: .scale(scale: 0.96)))
            Spacer()
            if longerThanUsual {
              HStack(spacing: 12) {
                RText("􀐫", RainbowType(size: 21, lineHeight: 25, tracking: 0, weight: .bold), weight: .bold, token: .labelQuaternary)
                RText(L.t("rnbw_rewards.longer_than_usual"),
                      RainbowType(size: 15, lineHeight: 20.25, tracking: 0, weight: .bold), weight: .bold, token: .labelQuaternary)
              }.padding(24).frame(maxWidth: .infinity).frame(height: 100)
                .background(Color(hex: 0x627EEA).opacity(0.06), in: RoundedRectangle(cornerRadius: 32))
                .transition(.opacity)
            }
          }.padding(.horizontal, 24).padding(.top, 384).padding(.bottom, 32).frame(height: geometry.size.height)
            .task {
              claimLabelIndex = 0
              while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { break }
                if claimLabelIndex > 0 && claimFinished {
                  try? await Task.sleep(for: .milliseconds(500))
                  break
                }
                withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .timingCurve(0.2, 0.9, 0.2, 1, duration: 1)) {
                  claimLabelIndex = 1
                }
              }
            }
        } else {
          VStack(spacing: 16) {
            RText(L.t("rnbw_rewards.claim.your_airdrop").uppercased(), .heading22, weight: .heavy, token: .labelQuaternary, align: .center)
            RText(AmountFormatting.nativeDisplay(Decimal(string: balance?.available.value ?? "0") ?? 0), .heading64, weight: .heavy, align: .center)
            RText("\(tokenAmount(balance?.available.amountInDecimal ?? "0")) RNBW", .title20, weight: .bold,
                  token: (balance?.available.amountInDecimal ?? "0") == "0" ? .labelQuaternary : .label, align: .center)
          }.frame(maxWidth: .infinity).padding(.top, 267)
          VStack(spacing: 24) {
            Spacer()
            RText(L.t("rnbw_rewards.claim.your_airdrop_description"),
                  RainbowType(size: 17, lineHeight: 25.5, tracking: 0.37, weight: .semibold),
                  color: Color(hex: 0x989A9E), align: .center)
            DelegationHoldToActivateButton(backgroundColor: .white, disabledBackgroundColor: .white.opacity(0.3),
              disabled: false,
              isProcessing: preparing, label: L.t("button.hold_to_authorize.hold_to_claim"),
              processingLabel: L.t("button.hold_to_authorize.claiming"), showBiometryIcon: false,
              height: 51, textColor: .black, progressColor: .black) {
                Task { await claim() }
              }.frame(width: 260)
          }.padding(.horizontal, 40).padding(.bottom, 32).frame(height: geometry.size.height)
        }
      }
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
      let response: RnbwAirdropResponse? = try? await PlatformClient().get("/rewards/GetAirdropBalance", query: [
        URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "currency", value: NativeCurrency.selected.code),
      ])
      if let response { balance = response.result }
    }
  }

  @MainActor private func claim() async {
    guard !preparing, !claiming, let address = model.account?.address else { return }
    if model.account?.ledgerDeviceID == nil { preparing = true }
    var claimStarted: Date?
    var warning: Task<Void, Never>?
    defer { warning?.cancel(); claiming = false }
    do {
      let prepareMessage = {
        preparing = true
        guard let message = balance?.message, !message.isEmpty else { throw URLError(.badServerResponse) }
        guard try WalletService.shared.ethereumAddress().lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
        return Data(message.utf8)
      }
      let signature: String
      if model.account?.ledgerDeviceID != nil {
        signature = try await WalletService.shared.signPersonalMessageAfterLedgerConnection(prepareMessage)
      } else {
        signature = try await WalletService.shared.signPersonalMessage(prepareMessage())
      }
      guard model.account?.address.lowercased() == address.lowercased() else { throw WalletError.invalidAddress }
      preparing = false
      claiming = true
      claimStarted = Date()
      claimFinished = false
      claimExiting = false
      spinning = false
      longerThanUsual = false
      warning = Task { @MainActor in
        try? await Task.sleep(for: .seconds(10))
        if !Task.isCancelled { longerThanUsual = true }
      }
      try await RnbwAirdropClaim.submit(address: address, signature: signature, currency: NativeCurrency.selected.code)
      let response: RnbwAirdropResponse = try await PlatformClient().get("/rewards/GetAirdropBalance", query: [
        URLQueryItem(name: "walletAddress", value: address),
        URLQueryItem(name: "currency", value: NativeCurrency.selected.code),
      ])
      balance = response.result
      if let claimStarted { await finishClaimAnimation(started: claimStarted) }
      withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .timingCurve(0.2, 0.9, 0.2, 1, duration: 1)) { claimed = true }
      await model.refreshUserAssets()
      Task {
        try? await Task.sleep(for: .seconds(5))
        await model.refreshUserAssets()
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
    try? await Task.sleep(for: .seconds(max(0, nextTick - elapsed)))
    withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .timingCurve(0.2, 0.9, 0.2, 1, duration: 1)) {
      claimExiting = true
    }
    try? await Task.sleep(for: .milliseconds(500))
  }

  private func tokenAmount(_ value: String) -> String {
    guard let amount = Decimal(string: value) else { return value }
    if value == "0" { return "0" }
    var input = amount
    var truncated = Decimal()
    NSDecimalRound(&truncated, &input, 1, .down)
    if truncated < Decimal(string: "0.01")! { return "< 0.01" }
    return AmountFormatting.grouped(truncated, fractionDigits: AmountFormatting.decimalPlaces(truncated))
  }
}
