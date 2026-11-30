// Port of src/features/cash/navigation/getAddCashRoute.ts
import SwiftUI
import UIKit


struct CashFlowScreen: View {
  let walletAddress: String
  let walletService: WalletService
  let signupEnabled: Bool
  let isHardwareWallet: Bool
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
  @State private var panelHeight: CGFloat = 0
  @State private var closingPanel = false
  @GestureState private var backdropDragging = false
  @Environment(\.colorScheme) private var colorScheme

  init(walletAddress: String, walletService: WalletService, signupEnabled: Bool, isHardwareWallet: Bool,
       initialScreen: Screen? = nil, showPaymentMethods: Bool = false, onClose: @escaping () -> Void) {
    self.walletAddress = walletAddress
    self.walletService = walletService
    self.signupEnabled = signupEnabled
    self.isHardwareWallet = isHardwareWallet
    self.onClose = onClose
    _screen = State(initialValue: CashSetupSession.shared.initialScreen(requested: initialScreen))
    _paymentMethodsPresented = State(initialValue: showPaymentMethods)
  }
  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .bottom) {
        if isPanel || isFullScreenCash || isFiatOnRamp {
          RColor.shellBlack.opacity(isFullScreenCash || isFiatOnRamp ? 1 : 0.7).ignoresSafeArea()
            .onTapGesture {
              if (!isFullScreenCash || isKeypadPanel) && !cashProcessing && !orderProcessing && !closingPanel {
                onClose()
              }
            }
            // Routes.ios.tsx:319,323 and config.tsx:197-207 use a draggable panelConfig backdrop.
            .gesture(DragGesture(coordinateSpace: .global)
              .updating($backdropDragging) { _, active, _ in active = true }
              .onChanged { if isDraggable { updatePanelDrag($0.translation.height) } }
              .onEnded { if isDraggable { finishPanelDrag(velocity: $0.velocity.height, completed: true, screenHeight: geometry.size.height) } })
            .onChange(of: backdropDragging) { _, active in
              if !active && isDraggable && dragOffset != 0 && !closingPanel {
                finishPanelDrag(velocity: 0, completed: false, screenHeight: geometry.size.height)
              }
            }
        }
        content(safeAreaInsets: geometry.safeAreaInsets)
          .fixedSize(horizontal: false, vertical: isPanel)
          .frame(maxWidth: .infinity, maxHeight: isPanel ? nil : .infinity, alignment: .top)
          .background(isPanel || isKeypadPanel ? RColor.listPanelBackground : .clear)
          .overlay(alignment: .top) {
            if isPanel {
              Capsule().fill(colorScheme == .dark ? RColor.cashGrabberSRGBDark : RColor.cashGrabberSRGBLight).frame(width: 36, height: 5)
                .padding(.top, 14)
                .allowsHitTesting(false)
            }
          }
          .overlay {
            if (isPanel || isKeypadPanel) && colorScheme == .dark {
              panelShape.strokeBorder(RColor.shellBlackAlpha0_4, lineWidth: 2 / 3)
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
          .background(GeometryReader { proxy in
            Color.clear.onAppear { panelHeight = proxy.size.height }
              .onChange(of: proxy.size.height) { _, height in panelHeight = height }
          })
          .background(PanModalBodyPan(
            enabled: isDraggable && !cashProcessing && !orderProcessing && !paymentMethodsPresented && !closingPanel,
            interactWithScrollView: true, expansion: 0, priorityRegions: [],
            windowFrameChanged: { _ in },
            changed: updatePanelDrag,
            ended: { _, velocity, completed in
              finishPanelDrag(velocity: velocity, completed: completed, screenHeight: geometry.size.height)
            }
          ))
          .ignoresSafeArea(.container, edges: isKeypadPanel ? .all : [])
          .mask {
            if (isFullScreenCash && !isKeypadPanel) || isFiatOnRamp {
              RoundedRectangle(cornerRadius: screenCornerRadius, style: .continuous).ignoresSafeArea()
            } else {
              Rectangle().ignoresSafeArea()
            }
          }
          .offset(y: isDraggable ? dragOffset : 0)
          .allowsHitTesting(!paymentMethodsPresented)
          .accessibilityHidden(paymentMethodsPresented)
        if paymentMethodsPresented {
          RColor.shellBlackAlpha0_7.ignoresSafeArea()
            .onTapGesture { paymentMethodsPresented = false }
          CashPaymentMethodsSheet(onClose: { paymentMethodsPresented = false })
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .background(RColor.listPanelBackground)
            .overlay {
              if colorScheme == .dark {
                RoundedRectangle(cornerRadius: 42, style: .continuous)
                  .strokeBorder(RColor.shellBlackAlpha0_4, lineWidth: 2 / 3)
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
  // PanModalPresentationController.swift:664-708,738-746,795-800.
  private func updatePanelDrag(_ value: CGFloat) {
    guard isDraggable && !cashProcessing && !orderProcessing && !closingPanel else { return }
    dragOffset = value < 0 ? 12 * asinh(value / 12) : value
  }

  private func finishPanelDrag(velocity: CGFloat, completed: Bool, screenHeight: CGFloat) {
    guard isDraggable && !cashProcessing && !orderProcessing && !closingPanel else {
      withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = 0 }
      return
    }
    let releaseVelocity = dragOffset < 0 ? velocity / cosh(dragOffset / 12) : velocity
    let dismiss = completed && (releaseVelocity > 300 || (abs(releaseVelocity) <= 300 && dragOffset >= panelHeight / 2))
    if dismiss {
      closingPanel = true
      withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = screenHeight }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { onClose() }
    } else {
      withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = 0 }
    }
  }
  // Routes.ios.tsx:306; config.tsx:239-249 uses expandedAssetSheetV2Config.
  private var isFiatOnRamp: Bool { if case .fiatOnRamp = screen { return true }; return false }
  private var isDraggable: Bool { isPanel || isFiatOnRamp }
  private var orderProcessing: Bool { screen == .addCash && orders.isProcessing }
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
        CashSignInScreen(onBack: { screen = .intro }, onSignedIn: { screen = .addCash })
      case .setup:
        CashDepositSetupScreen(onClose: onClose, onComplete: { screen = .addCash }, onOtherMethods: { screen = .fiatOnRamp })
      case .addCash:
        AddCashSheet(walletAddress: walletAddress, walletService: walletService, keypad: $keypad, processing: $cashProcessing, keypadPresented: $keypadPresented,
                     safeAreaInsets: safeAreaInsets,
                     addCashRate: CashFeePolicy.rate(for: membership.tier.appearance),
                     onAddCard: { CashSetupSession.shared.beginCardSetup(); screen = .setup },
                     onRecover: { CashSetupSession.shared.beginRecovery(); screen = .setup },
                     onPaymentMethods: { paymentMethodsPresented = true }, onClose: onClose)
      case .fiatOnRamp:
        FiatOnRampSheet(walletAddress: walletAddress, onClose: onClose, safeAreaTop: safeAreaInsets.top)
      }
    }
  }
}
