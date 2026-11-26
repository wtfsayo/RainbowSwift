// Port of src/features/hardware-wallet/screens/PairHardwareWalletAgainSheet.tsx
// └── HardwareWalletTxNavigator: 534pt sheet → title/subtitle → Nano X illustration → error action.
import SwiftUI

struct LedgerSigningSheet: View {
  @ObservedObject var state: LedgerSigningState
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let title = state.phase == .rejected ? "hardware_wallets.transaction_rejected" : state.phase == .confirming ? "hardware_wallets.confirm_on_device" : "hardware_wallets.looking_for_devices"
    let subtitle = state.phase == .rejected ? "hardware_wallets.please_try_again" : state.phase == .confirming ? "hardware_wallets.connected_and_ready" : "hardware_wallets.make_sure_bluetooth_enabled"
    Group {
      if state.phase == .blindSigning {
        blindSigningInstructions
      } else if state.phase == .openApp || state.phase == .unlock {
        deviceError
      } else {
    VStack(spacing: 20) {
      RText(L.t(title), .heading26, weight: .bold, align: .center)
      RText(L.t(subtitle), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
      ZStack {
        Image(colorScheme == .dark ? "dot-grid-dark" : "dot-grid-light").resizable().scaledToFit()
        Image("ledger-nano").resizable().scaledToFit().frame(width: 216, height: 292)
      }.frame(maxHeight: .infinity)
      if state.phase == .rejected {
        Button { state.retry() } label: {
          RText(L.t("button.try_again"), .body17, weight: .heavy, token: .labelSecondary)
            .frame(width: 110, height: 46).rainbowBackground(.fillSecondary, in: Capsule())
        }.buttonStyle(.pressAnimation(scaleTo: 0.9))
      }
    }
    .padding(.horizontal, 36).padding(.top, 55).padding(.bottom, 30)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .rainbowBackgroundMode(.surfaceSecondary)
      }
    }
    .onDisappear { if state.presented { state.cancel() } }
  }

  private var deviceError: some View {
    VStack(spacing: 20) {
      RText(L.t(state.phase == .openApp ? "hardware_wallets.open_eth_app" : "hardware_wallets.unlock_ledger"), .heading26, weight: .bold, align: .center)
      RText(L.t("hardware_wallets.open_eth_app_description"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
      Image(state.phase == .openApp ? "ledger-nano-eth-app" : "ledger-nano-unlock")
        .resizable().scaledToFit()
      RText(L.t("hardware_wallets.enter_passcode"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
      Spacer()
    }
    .padding(.horizontal, 36).padding(.top, 55)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .rainbowBackgroundMode(.surfaceSecondary)
  }

  private var blindSigningInstructions: some View {
    VStack(spacing: 20) {
      RText(L.t("hardware_wallets.enable_blind_signing"), .heading26, weight: .bold, align: .center)
      RText(L.t("hardware_wallets.blind_signing_description"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary, align: .center)
      ForEach(1...3, id: \.self) { index in
        HStack(alignment: .top, spacing: 20) {
          RText("\(index)", .body17, weight: .bold).frame(width: 28, height: 28)
          VStack(alignment: .leading, spacing: 6) {
            RText(L.t("hardware_wallets.blind_signing_instructions.step_\(index).title"), .body17, weight: .bold)
            RText(L.t("hardware_wallets.blind_signing_instructions.step_\(index).description"), RainbowType(size: 15, lineHeight: 20.25, tracking: 0.44, weight: .semibold), token: .labelTertiary)
          }
        }
      }
      Spacer()
      Button { state.retry() } label: {
        RText(L.t("hardware_wallets.blind_signing_enabled"), .title20, weight: .heavy, align: .center)
          .frame(maxWidth: .infinity).frame(height: 56).rainbowBackground(.purple, in: Capsule())
      }.buttonStyle(.pressAnimation(scaleTo: 0.9))
    }
    .padding(.horizontal, 36).padding(.top, 55).padding(.bottom, 30)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .rainbowBackgroundMode(.surfaceSecondary)
  }
}
