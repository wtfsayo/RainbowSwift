// Port of src/features/hardware-wallet/screens/PairHardwareWalletAgainSheet.tsx
// └── HardwareWalletTxNavigator: 534pt sheet → title/subtitle → Nano X illustration → error action.
import SwiftUI

struct LedgerSigningSheet: View {
  @ObservedObject var state: LedgerSigningState
  @Environment(\.colorScheme) private var colorScheme
  @State private var indicatorVisible = true

  var body: some View {
    let title = state.phase == .rejected ? "hardware_wallets.transaction_rejected" : state.phase == .confirming ? "hardware_wallets.confirm_on_device" : "hardware_wallets.looking_for_devices"
    let subtitle = state.phase == .rejected ? "hardware_wallets.please_try_again" : state.phase == .confirming ? "hardware_wallets.connected_and_ready" : "hardware_wallets.make_sure_bluetooth_enabled"
    Group {
      if state.phase == .openApp || state.phase == .unlock {
        LedgerDeviceError(openApp: state.phase == .openApp)
      } else {
        GeometryReader { geometry in
          let scale: CGFloat = UIScreen.main.bounds.height <= 667 ? 0.9 : 1
          let mode: RColorMode = colorScheme == .dark ? .dark : .light
          let red = RBackground.red.resolve(mode: mode, accent: nil).color
          let green = RBackground.green.resolve(mode: mode, accent: nil).color
          let yellow = RBackground.yellow.resolve(mode: mode, accent: nil).color
          ZStack(alignment: .top) {
            Image(colorScheme == .dark ? "dot-grid-dark" : "dot-grid-light")
              .resizable().frame(width: geometry.size.width * scale, height: geometry.size.width * scale)
              .overlay {
                // PairHardwareWalletAgainSheet.tsx:107-113 uses ImageBackground's cover sizing.
                Image("ledger-nano").resizable().scaledToFill()
                  .frame(width: 216 * scale, height: 292 * scale).clipped()
                  .overlay(alignment: .top) {
                    HStack(spacing: 8) {
                      RText("Nano X", .body17, weight: .semibold)
                      ZStack {
                        Circle().fill(state.phase == .rejected ? red : state.phase == .confirming ? green : RColor.surfaceSecondary)
                        if state.phase != .confirming {
                          Circle().fill(yellow).opacity(indicatorVisible ? 1 : 0)
                        }
                      }
                      .frame(width: 9, height: 9)
                      .shadow(color: (state.phase == .rejected ? red : state.phase == .confirming ? green : yellow).opacity(0.5), radius: 15)
                    }
                    .padding(.horizontal, 12).frame(height: 36)
                    .background(RColor.surfaceSecondaryElevated, in: Capsule())
                    .rainbowShadow(RShadow.s12)
                    .offset(y: 292 * scale / 2 + 80)
                  }
              }
              .position(x: geometry.size.width / 2, y: geometry.size.height - 54 - geometry.size.width * scale / 2)
            VStack(spacing: 20) {
              RText(L.t(title), .heading26, weight: .bold, align: .center)
              RText(L.t(subtitle), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
            }.padding(.horizontal, 36).padding(.top, 55)
            if state.phase == .rejected {
              VStack {
                Spacer()
                Button { state.retry() } label: {
                  RText(L.t("button.try_again"), .body17, weight: .heavy, token: .labelSecondary)
                    .frame(width: 110, height: 46).rainbowBackground(.fillSecondary, in: Capsule())
                }.buttonStyle(.pressAnimation(scaleTo: 0.9))
              }.padding(.bottom, 20)
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
    }
    .rainbowBackgroundMode(.surfaceSecondary)
    .panModalSheet(isPresented: Binding(
      get: { state.phase == .blindSigning },
      set: { if !$0 && state.phase == .blindSigning { state.cancel() } }
    ), longFormHeight: .full, backdropOpacity: 1, background: RColor.surfaceSecondary,
       transitionDuration: 0.2, springDamping: 1) {
      LedgerBlindSigningInstructions(label: "hardware_wallets.blind_signing_enabled", disabled: false) { state.cancel() }
    }
    .onAppear {
      withAnimation(.timingCurve(0.455, 0.03, 0.515, 0.955, duration: 0.3).delay(1).repeatForever(autoreverses: true)) { indicatorVisible = false }
    }
    .onDisappear { if state.presented && state.phase != .blindSigning { state.cancel() } }
  }
}

struct LedgerDeviceError: View {
  let openApp: Bool

  var body: some View {
    GeometryReader { geometry in
      let width = geometry.size.width - 36
      ZStack(alignment: .topLeading) {
        VStack(spacing: 20) {
          RText(L.t(openApp ? "hardware_wallets.open_eth_app" : "hardware_wallets.unlock_ledger"), .heading26, weight: .bold, align: .center)
          RText(L.t("hardware_wallets.open_eth_app_description"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
        }.frame(maxWidth: .infinity).padding(.horizontal, 36).padding(.top, 55)
        VStack(spacing: 0) {
          Image(openApp ? "ledger-nano-eth-app" : "ledger-nano-unlock")
            .resizable().frame(width: width, height: width / 1.547).padding(.leading, 36)
          RText(L.t("hardware_wallets.enter_passcode"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
            .frame(maxWidth: .infinity).padding(.horizontal, 36).offset(y: -35)
        }.padding(.top, 148)
      }
    }.rainbowBackgroundMode(.surfaceSecondary)
  }
}

struct LedgerBlindSigningInstructions: View {
  let label: String
  let disabled: Bool
  let action: () -> Void
  @Environment(\.openURL) private var openURL
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let small = UIScreen.main.bounds.height <= 667
    ZStack(alignment: .bottom) {
      RColor.surfaceSecondary.ignoresSafeArea()
      VStack(alignment: .leading, spacing: small ? 36 : 80) {
        VStack(spacing: 20) {
          RText(L.t("hardware_wallets.enable_blind_signing"), .heading26, weight: .bold, align: .center)
          VStack(spacing: 10) {
            RText(L.t("hardware_wallets.blind_signing_description"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
            Button {
              if let url = URL(string: "https://www.ledger.com/academy/enable-blind-signing-why-when-and-how-to-stay-safe") { openURL(url) }
            } label: {
              RText(L.t("hardware_wallets.learn_more"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), color: RColor.blue, align: .center)
            }.buttonStyle(.pressAnimation(scaleTo: 0.9))
          }
        }.frame(maxWidth: .infinity)
        VStack(alignment: .leading, spacing: small ? 32 : 44) {
          ForEach(1...3, id: \.self) { index in
            HStack(alignment: .top, spacing: 20) {
              RText("\(index)", .body17, weight: .bold)
                .frame(width: 28, height: 28)
                .background(RColor.surfaceSecondaryElevated, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(RForeground.buttonStrokeSecondary.resolve(mode: colorScheme == .dark ? .dark : .light), lineWidth: 1))
                .rainbowShadow([
                  ShadowLayer(x: 0, y: 8, blur: 24, color: RForeground.shadowFar.resolve(mode: colorScheme == .dark ? .dark : .light), opacity: colorScheme == .dark ? 0.32 : 0.12),
                  ShadowLayer(x: 0, y: 2, blur: 6, color: .black, opacity: 0.02),
                ])
              VStack(alignment: .leading, spacing: 12) {
                RText(L.t("hardware_wallets.blind_signing_instructions.step_\(index).title"), .body17, weight: .heavy)
                RText(L.t("hardware_wallets.blind_signing_instructions.step_\(index).description"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .medium), token: .labelSecondary)
              }.frame(width: UIScreen.main.bounds.width - 2 * 36 - 2 * 20, alignment: .leading)
              .fixedSize(horizontal: false, vertical: true)
            }
          }
        }.frame(width: 28 + 20 + UIScreen.main.bounds.width - 2 * 36 - 2 * 20)
        Spacer(minLength: 0)
      }.padding(.horizontal, 36).padding(.top, 55)
      Button(action: action) {
        RText(L.t(label), .title20, weight: .heavy, align: .center)
          .frame(maxWidth: .infinity).frame(height: 56).rainbowBackground(.purple, in: Capsule())
      }.disabled(disabled).buttonStyle(.pressAnimation(scaleTo: 0.9))
        .padding(.horizontal, 20).padding(.bottom, 54 - (UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.bottom ?? 0))
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
      .rainbowBackgroundMode(.surfaceSecondary)
  }
}
