// Port of src/features/cash/screens/cash-deposit-intro-panel/CashDepositIntroPanel.tsx
// Intro panel: sign in, dollar hero, feature rows, setup action, other methods; paused signup status panel.
import SwiftUI

struct CashDepositIntroPanel: View {
  let signupEnabled: Bool
  let isHardwareWallet: Bool
  let onSetup: () -> Void
  let onSignIn: () -> Void
  let onOtherMethods: () -> Void
  @State private var showUnsupported = false

  var body: some View {
    Group {
      if signupEnabled { intro } else { signupPaused }
    }
    .background {
      if signupEnabled {
        LinearGradient(colors: [RColor.cashIntroGradient, .clear], startPoint: .top, endPoint: .bottom)
      }
    }
    .alert(L.t("cash.add_wallet.unsupported_title"), isPresented: $showUnsupported) {
      Button(L.t("cash.add_wallet.cancel"), role: .cancel) {}
    } message: { Text(L.t("cash.add_wallet.hardware_description")) }
  }
  private var intro: some View {
    VStack(spacing: 0) {
      HStack {
        Spacer()
        Button(action: onSignIn) { RText(L.t("cash.deposit_intro.sign_in"), .body17, weight: .bold, token: .blue) }
          .accessibilityIdentifier("cash-deposit-intro-sign-in")
      }.padding(.horizontal, 24).padding(.top, 28)
      VStack(spacing: 24) {
        RText("$", .heading64, weight: .black, token: .blue)
          .scaleEffect(1.5).padding(.vertical, 20)
        RText(L.t("cash.deposit_intro.introducing").uppercased(), .body17, weight: .heavy, token: .blue)
        RText(L.t("cash.deposit_intro.title"), .heading44, weight: .heavy, align: .center)
      }.frame(maxWidth: .infinity).padding(.top, 32)
      VStack(alignment: .leading, spacing: 32) {
        feature("person.crop.circle", L.t("cash.deposit_intro.encrypted_feature"))
        feature("bolt.fill", L.t("cash.deposit_intro.instant_feature"))
      }.padding(.horizontal, 28).padding(.top, 44)
      VStack(spacing: 24) {
        VStack(spacing: 16) {
          Button {
            if isHardwareWallet { showUnsupported = true } else { onSetup() }
          } label: {
            RText(L.t("cash.deposit_intro.set_up_account"), .heading22, weight: .heavy, token: .white)
              .frame(maxWidth: .infinity).frame(height: 48).background(RColor.blue, in: Capsule())
          }.accessibilityIdentifier("cash-deposit-intro-set-up-account")
          RText(L.t("cash.deposit_intro.availability_disclaimer"), .sub15, weight: .semibold, token: .labelTertiary, align: .center)
        }
        RColor.separator.frame(height: 1).padding(.horizontal, -20)
        Button(action: onOtherMethods) {
          RText(L.t("cash.deposit_intro.other_deposit_methods"), .body17, weight: .heavy, token: .blue)
        }.accessibilityIdentifier("cash-deposit-intro-other-deposit-methods")
      }.padding(.horizontal, 20).padding(.top, 44).padding(.bottom, 32)
    }
  }
  private func feature(_ icon: String, _ text: String) -> some View {
    HStack(spacing: 16) {
      Image(systemName: icon).font(.system(size: 30, weight: .medium)).foregroundStyle(RColor.blue).frame(width: 40)
      RText(text, .body17, weight: .semibold)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private var signupPaused: some View {
    VStack(alignment: .leading, spacing: 0) {
      Image(systemName: "xmark.circle.fill").font(.system(size: 46, weight: .heavy)).foregroundStyle(RColor.Legacy.red).frame(height: 64)
      VStack(alignment: .leading, spacing: 24) {
        RText(L.t("cash.deposit_intro.signup_paused_title"), .heading26, weight: .heavy)
        RText(L.t("cash.deposit_intro.signup_paused_description"), .body17, weight: .bold, token: .labelQuaternary)
      }.padding(.top, 32)
      VStack(spacing: 16) {
        Button(action: onSignIn) {
          RText(L.t("cash.deposit_intro.sign_in"), .heading22, weight: .heavy, token: .blue)
            .frame(maxWidth: .infinity).frame(height: 48).background(RColor.blue.opacity(0.12), in: Capsule())
        }.accessibilityIdentifier("cash-deposit-intro-sign-in")
        Button(action: onOtherMethods) {
          RText(L.t("cash.deposit_intro.other_deposit_methods"), .heading22, weight: .heavy, token: .blue).frame(maxWidth: .infinity).frame(height: 48)
        }.accessibilityIdentifier("cash-deposit-intro-other-deposit-methods")
      }.padding(.top, 32)
    }.padding(.horizontal, 32).padding(.top, 52).padding(.bottom, 20)
      .accessibilityIdentifier("cash-deposit-intro-signup-paused")
  }
}
