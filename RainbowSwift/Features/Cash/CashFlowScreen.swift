// Port of src/features/cash/navigation/getAddCashRoute.ts
// Cash entry: intro or setup, sign in, add cash, payment methods, card setup.
import SwiftUI

struct CashFlowScreen: View {
  let walletAddress: String
  let walletService: WalletService
  let signupEnabled: Bool
  let isHardwareWallet: Bool
  let reviewDelay: TimeInterval
  let onClose: () -> Void
  private enum Screen { case intro, signIn, setup, addCash, paymentMethods, fiatOnRamp }
  @State private var membership = MembershipStore()
  @State private var screen: Screen
  @State private var keypad = false
  @State private var dragOffset: CGFloat = 0

  init(walletAddress: String, walletService: WalletService, signupEnabled: Bool, isHardwareWallet: Bool,
       reviewDelay: TimeInterval, onClose: @escaping () -> Void) {
    self.walletAddress = walletAddress
    self.walletService = walletService
    self.signupEnabled = signupEnabled
    self.isHardwareWallet = isHardwareWallet
    self.reviewDelay = reviewDelay
    self.onClose = onClose
    let account = CashAccountStore.shared
    let setup = CashSetupSession.shared
    _screen = State(initialValue: account.userID != nil ? .addCash : (setup.phoneVerified ? .setup : .intro))
  }
  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .bottom) {
        if isPanel {
          Color.black.opacity(0.7).ignoresSafeArea()
            .onTapGesture(perform: onClose)
        }
        content
          .fixedSize(horizontal: false, vertical: isPanel)
          .frame(maxWidth: .infinity, maxHeight: isPanel ? nil : .infinity, alignment: .top)
          .background(isPanel ? RColor.listPanelBackground : .clear)
          .overlay(alignment: .top) {
            if isPanel {
              Capsule().fill(Color.white.opacity(0.3)).frame(width: 36, height: 5)
                .padding(.top, 14)
                .gesture(DragGesture().onChanged { dragOffset = max(0, $0.translation.height) }
                  .onEnded { value in
                    if value.translation.height > 100 { onClose() }
                    else { dragOffset = 0 }
                  })
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: isPanel ? 42 : 0, style: .continuous))
          .padding(.horizontal, isPanel ? 8 : 0)
          .padding(.bottom, isPanel ? 8 - geometry.safeAreaInsets.bottom : 0)
          .offset(y: isPanel ? dragOffset : 0)
      }
    }
    .task {
      let setup = CashSetupSession.shared
      await membership.load(address: walletAddress)
      if case .setup = screen, setup.phoneVerified, setup.kycSubmitted { await setup.checkKYC() }
    }
  }
  private var isPanel: Bool {
    switch screen {
    case .intro, .paymentMethods: return true
    case .addCash: return !keypad
    default: return false
    }
  }
  @ViewBuilder private var content: some View {
    Group {
      switch screen {
      case .intro:
        CashDepositIntroPanel(signupEnabled: signupEnabled, isHardwareWallet: isHardwareWallet,
                              onSetup: { screen = .setup }, onSignIn: { screen = .signIn }, onOtherMethods: { screen = .fiatOnRamp })
      case .signIn:
        CashSignInScreen(onBack: { screen = .intro }, onSignedIn: { _, _ in screen = .addCash })
      case .setup:
        CashDepositSetupScreen(reviewDelay: reviewDelay, onClose: onClose, onComplete: { screen = .addCash })
      case .addCash:
        AddCashSheet(walletAddress: walletAddress, walletService: walletService, keypad: $keypad,
                     addCashRate: membership.tier.level == "STAKING_TIER_LEVEL_BLACK" ? 1 : Decimal(string: "0.97")!,
                     onAddCard: { CashSetupSession.shared.step = .cardDetails; screen = .setup },
                     onRecover: { CashSetupSession.shared.reset(); CashSetupSession.shared.restoringAccess = true; screen = .setup },
                     onPaymentMethods: { screen = .paymentMethods }, onClose: onClose)
      case .paymentMethods:
        CashPaymentMethodsSheet(onClose: { screen = .addCash })
      case .fiatOnRamp:
        FiatOnRampSheet(walletAddress: walletAddress, onClose: onClose)
      }
    }
  }
}
