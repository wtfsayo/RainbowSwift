// Port of src/features/cash/screens/cash-deposit-intro-panel/CashDepositIntroPanel.tsx
import SwiftUI

struct CashDepositIntroPanel: View {
  let signupEnabled: Bool
  let isHardwareWallet: Bool
  let onSetup: () -> Void
  let onSignIn: () -> Void
  let onOtherMethods: () -> Void
  @State private var showUnsupported = false
  @Environment(\.colorScheme) private var colorScheme

  private let featureType = RainbowType(size: 17, lineHeight: 17 * 1.35, tracking: 0.37, weight: .semibold)

  var body: some View {
    Group {
      if signupEnabled { intro } else { signupPaused }
    }
    .background {
      if signupEnabled {
        // src/features/cash/screens/cash-deposit-intro-panel/CashDepositIntroPanel.tsx:24,33-35.
        LinearGradient(colors: [RColor.cashIntroGradient.reinterpretedAsSRGB(), .clear], startPoint: .top, endPoint: .bottom)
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
      VStack(spacing: 0) {
        Text("$")
          .font(.custom(RainbowWeight.black.rawValue, size: 118))
          .tracking(0.37)
          .foregroundStyle(RColor.cashIntroBlue)
          .frame(height: 120)
          .rotationEffect(.degrees(-4.7), anchor: .center)
          .shadow(color: RColor.cashIntroBlue.opacity(colorScheme == .dark ? 0.2 : 0), radius: 36)
          .padding(.top, -47.0 / 3.0)
          .padding(.bottom, -46.0 / 3.0)
        VStack(spacing: 24) {
          // CashDepositIntroPanel.tsx:126-132,196-200,229-232 overrides the
          // rendered line boxes but retains the 17pt and 44pt token trims.
          Text(L.t("cash.deposit_intro.introducing").uppercased())
            .font(.custom(RainbowWeight.heavy.rawValue, size: 16)).tracking(0.6)
            .foregroundStyle(RColor.blue).frame(height: 18)
            .modifier(CapsizeTrim(size: 17, lineHeight: 22))
          Text(L.t("cash.deposit_intro.title"))
            .font(.custom(RainbowWeight.heavy.rawValue, size: 41)).tracking(0.37)
            .foregroundStyle(RColor.label).multilineTextAlignment(.center).frame(height: 45)
            .modifier(CapsizeTrim(size: 44, lineHeight: 52))
        }.padding(.top, 24)
      }.frame(maxWidth: .infinity).padding(.top, 32)
      VStack(alignment: .leading, spacing: 32) {
        feature("\u{1004E3}", L.t("cash.deposit_intro.encrypted_feature"))
        feature("\u{1002E6}", L.t("cash.deposit_intro.instant_feature"))
      }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 28).padding(.top, 44)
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
      RText(icon, .heading30, weight: .medium, token: .blue, align: .center).frame(width: 40)
      // CashDepositIntroFeatureRow.tsx:16-23 gives the copy the row's remaining width.
      RText(text, featureType)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .layoutPriority(1)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
  private var signupPaused: some View {
    VStack(alignment: .leading, spacing: 0) {
      RText("􀁠", RainbowType(size: 46, lineHeight: 64, tracking: 0.37, weight: .heavy), token: .red).frame(height: 64)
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

