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
        AddCashSheet(walletAddress: walletAddress, walletService: walletService,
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
    .task {
      let setup = CashSetupSession.shared
      await membership.load(address: walletAddress)
      if case .setup = screen, setup.phoneVerified, setup.kycSubmitted { await setup.checkKYC() }
    }
  }
}
