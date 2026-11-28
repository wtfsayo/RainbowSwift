// Port of src/features/cash/navigation/getAddCashRoute.ts
// Cash entry: intro or setup, sign in, add cash, payment methods, card setup.
import SwiftUI
import UIKit

let screenCornerRadius = (UIScreen.main.value(forKey: "_displayCornerRadius") as? NSNumber).map { CGFloat(truncating: $0) } ?? 0

struct CashFlowScreen: View {
  let walletAddress: String
  let walletService: WalletService
  let signupEnabled: Bool
  let isHardwareWallet: Bool
  let reviewDelay: TimeInterval
  let onClose: () -> Void
  enum Screen { case intro, signIn, setup, addCash, fiatOnRamp }
  @State private var membership = MembershipStore()
  @State private var screen: Screen
  @State private var keypad = false
  @State private var keypadPresented = false
  @State private var cashProcessing = false
  @State private var paymentMethodsPresented = false
  @State private var orders = CashBuyOrderStore.shared
  @State private var dragOffset: CGFloat = 0
  @Environment(\.colorScheme) private var colorScheme

  init(walletAddress: String, walletService: WalletService, signupEnabled: Bool, isHardwareWallet: Bool,
       reviewDelay: TimeInterval, initialScreen: Screen? = nil, showPaymentMethods: Bool = false, onClose: @escaping () -> Void) {
    self.walletAddress = walletAddress
    self.walletService = walletService
    self.signupEnabled = signupEnabled
    self.isHardwareWallet = isHardwareWallet
    self.reviewDelay = reviewDelay
    self.onClose = onClose
    let account = CashAccountStore.shared
    let setup = CashSetupSession.shared
    _screen = State(initialValue: initialScreen ?? (account.userID != nil ? .addCash : (setup.phoneVerified ? .setup : .intro)))
    _paymentMethodsPresented = State(initialValue: showPaymentMethods)
  }
  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .bottom) {
        if isPanel || isFullScreenCash {
          Color.black.opacity(isFullScreenCash ? 1 : 0.7).ignoresSafeArea()
            .onTapGesture {
              if (!isFullScreenCash || isKeypadPanel) && !cashProcessing && !orderProcessing {
                onClose()
              }
            }
        }
        content(safeAreaInsets: geometry.safeAreaInsets)
          .fixedSize(horizontal: false, vertical: isPanel)
          .frame(maxWidth: .infinity, maxHeight: isPanel ? nil : .infinity, alignment: .top)
          .background(isPanel || isKeypadPanel ? RColor.listPanelBackground : .clear)
          .overlay(alignment: .top) {
            if isPanel {
              Capsule().fill(colorScheme == .dark ? Color(red: 245 / 255, green: 248 / 255, blue: 1).opacity(0.3) : Color(red: 59 / 255, green: 66 / 255, blue: 83 / 255).opacity(0.3)).frame(width: 36, height: 5)
                .padding(.top, 14)
                .gesture(DragGesture().onChanged { if !cashProcessing && !orderProcessing { dragOffset = max(0, $0.translation.height) } }
                  .onEnded { value in
                    if value.translation.height > 100 && !cashProcessing && !orderProcessing { onClose() }
                    else { dragOffset = 0 }
                  })
            }
          }
          .overlay {
            if (isPanel || isKeypadPanel) && colorScheme == .dark {
              panelShape.strokeBorder(Color.black.opacity(0.4), lineWidth: 2 / 3)
                .allowsHitTesting(false)
              if isPanel {
                panelShape.inset(by: 2 / 3).strokeBorder(RColor.separatorSecondary, lineWidth: 4 / 3)
                  .allowsHitTesting(false)
              }
            }
          }
          .mask {
            if isPanel || isKeypadPanel { panelShape }
            else { Rectangle().ignoresSafeArea() }
          }
          .padding(.horizontal, isPanel ? 8 : 0)
          .padding(.bottom, isPanel ? (screen == .addCash ? 8 : max(geometry.safeAreaInsets.bottom, 8)) - geometry.safeAreaInsets.bottom : 0)
          .ignoresSafeArea(.container, edges: isKeypadPanel ? .all : [])
          .mask {
            if isFullScreenCash && !isKeypadPanel {
              RoundedRectangle(cornerRadius: screenCornerRadius, style: .continuous).ignoresSafeArea()
            } else {
              Rectangle().ignoresSafeArea()
            }
          }
          .offset(y: isPanel ? dragOffset : 0)
          .allowsHitTesting(!paymentMethodsPresented)
          .accessibilityHidden(paymentMethodsPresented)
        if paymentMethodsPresented {
          Color.black.opacity(0.7).ignoresSafeArea()
            .onTapGesture { paymentMethodsPresented = false }
          CashPaymentMethodsSheet(onClose: { paymentMethodsPresented = false })
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .background(RColor.listPanelBackground)
            .overlay {
              if colorScheme == .dark {
                RoundedRectangle(cornerRadius: 42, style: .continuous)
                  .strokeBorder(Color.black.opacity(0.4), lineWidth: 2 / 3)
                  .allowsHitTesting(false)
                RoundedRectangle(cornerRadius: 42, style: .continuous)
                  .inset(by: 2 / 3).strokeBorder(RColor.separatorSecondary, lineWidth: 4 / 3)
                  .allowsHitTesting(false)
              }
            }
            .clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
            .padding(.horizontal, 8)
            .padding(.bottom, max(geometry.safeAreaInsets.bottom, 8) - geometry.safeAreaInsets.bottom)
            .accessibilityAddTraits(.isModal)
        }
      }
    }
    .task {
      let setup = CashSetupSession.shared
      await membership.load(address: walletAddress)
      if case .setup = screen, setup.phoneVerified, setup.kycSubmitted { await setup.checkKYC() }
    }
  }
  private var orderProcessing: Bool {
    guard screen == .addCash else { return false }
    switch orders.state {
    case .submitting, .probing, .polling: return true
    default: return false
    }
  }
  private var isKeypadPanel: Bool {
    if case .addCash = screen { return keypadPresented }
    return false
  }
  private var isFullScreenCash: Bool {
    switch screen {
    case .setup, .signIn: return true
    default: return isKeypadPanel
    }
  }
  private var panelShape: UnevenRoundedRectangle {
    let top = isKeypadPanel ? screenCornerRadius : (isPanel ? (screen == .addCash ? 44 : 42) : 0)
    let bottom = isKeypadPanel ? screenCornerRadius : (isPanel ? (screen == .addCash ? max(0, screenCornerRadius - 8) : 42) : 0)
    return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                  bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
  }
  private var isPanel: Bool {
    switch screen {
    case .intro: return true
    case .addCash: return !keypadPresented
    default: return false
    }
  }
  @ViewBuilder private func content(safeAreaInsets: EdgeInsets) -> some View {
    Group {
      switch screen {
      case .intro:
        CashDepositIntroPanel(signupEnabled: signupEnabled, isHardwareWallet: isHardwareWallet,
                              onSetup: { screen = .setup }, onSignIn: { screen = .signIn }, onOtherMethods: { screen = .fiatOnRamp })
      case .signIn:
        CashSignInScreen(onBack: { screen = .intro }, onSignedIn: { _, _ in screen = .addCash })
      case .setup:
        CashDepositSetupScreen(reviewDelay: reviewDelay, onClose: onClose, onComplete: { screen = .addCash }, onOtherMethods: { screen = .fiatOnRamp })
      case .addCash:
        AddCashSheet(walletAddress: walletAddress, walletService: walletService, keypad: $keypad, processing: $cashProcessing, keypadPresented: $keypadPresented,
                     safeAreaInsets: safeAreaInsets,
                     addCashRate: membership.tier.level == "STAKING_TIER_LEVEL_BLACK" ? 1 : Decimal(string: "0.97")!,
                     onAddCard: { CashSetupSession.shared.step = .cardDetails; screen = .setup },
                     onRecover: { CashSetupSession.shared.reset(); CashSetupSession.shared.restoringAccess = true; screen = .setup },
                     onPaymentMethods: { paymentMethodsPresented = true }, onClose: onClose)
      case .fiatOnRamp:
        FiatOnRampSheet(walletAddress: walletAddress, onClose: onClose, safeAreaTop: safeAreaInsets.top)
      }
    }
  }
}
