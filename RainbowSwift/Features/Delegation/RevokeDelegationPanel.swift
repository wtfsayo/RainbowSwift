// Port of src/features/delegation/screens/RevokeDelegationPanel.tsx
// Route: Routes.REVOKE_DELEGATION_PANEL with panelConfig (Routes.ios.tsx:295; navigation/config.tsx:197-208): clear cover over a
// 0.7 black backdrop, tap / drag to dismiss.
//
// PanelSheet (radius 42, handle top 14, horizontal inset 8, bottom max(safeArea, 8))       PanelSheet.tsx:17-24,150-193
// ├── Box center, top 44, horizontal 20                                                    :373-420
// │   ├── lock icon 52×52 radius 16 border 1.926 white@0.1, gradient, 20pt heavy glyph     :375-399
// │   ├── title 26pt heavy label, top 24                                                   :402-406
// │   └── subtitle 17pt semibold labelSecondary, width 295, top 24                         :409-413
// ├── Separator separatorTertiary, top 24, horizontal 20                                   :417-419
// ├── Hold button 48 high, top 24, horizontal 20 (default gradient capsule behind)         :422-458
// └── gas row: gas-pump glyph 13 heavy + fee text 13, top 24 bottom 24                     :462-486
import SwiftUI
import UIKit


// MARK: - Sheet content (:64-119)

private struct RevokeSheetContent {
  let title: String
  let subtitle: String
  let buttonLabel: String
  let accentColor: Color

  private static let defaultAccent = RColor.Delegation.lockPurple // DEFAULT_LOCK_ACCENT_COLOR = DEFAULT_LOCK_GRADIENT_COLORS[1]

  init(reason: DelegationRevokeReason, chainName: String) {
    func text(_ key: String, _ args: [String: String] = [:]) -> String { L.t("wallet.delegations.revoke_panel.\(key)", args) }
    switch reason {
    case .disableSmartWallet:
      self.init(text("disable_smart_wallet_title"), text("disable_smart_wallet_subtitle"), text("disable_smart_wallet_button"), Self.defaultAccent)
    case .disableSingleNetwork:
      self.init(text("disable_single_network_title", ["network": chainName]), text("disable_single_network_subtitle"),
                text("disable_single_network_button"), Self.defaultAccent)
    case .disableThirdParty:
      self.init(text("disable_third_party_title"), text("disable_third_party_subtitle"), text("disable_third_party_button"), Self.defaultAccent)
    case .alertVulnerability:
      self.init(text("alert_vulnerability_title"), text("alert_vulnerability_subtitle"), text("alert_vulnerability_button"), .red60)
    case .alertBug:
      self.init(text("alert_bug_title"), text("alert_bug_subtitle"), text("alert_bug_button"), .red60)
    case .alertUnrecognized:
      self.init(text("alert_unrecognized_title"), text("alert_unrecognized_subtitle"), text("alert_unrecognized_button"), Self.defaultAccent)
    case .alertUnspecified:
      self.init(text("alert_unspecified_title"), text("alert_unspecified_subtitle"), text("alert_unspecified_button"), Self.defaultAccent)
    }
  }

  private init(_ title: String, _ subtitle: String, _ buttonLabel: String, _ accentColor: Color) {
    self.title = title
    self.subtitle = subtitle
    self.buttonLabel = buttonLabel
    self.accentColor = accentColor
  }
}

// MARK: - Fee text (convertAmountToNativeDisplayWorklet(amount, currency, useThreshold = true), nativeDisplay.ts:53-82)

enum DelegationFeeFormat {
  static func nativeDisplay(_ amount: Double, currency: NativeCurrency) -> String {
    let decimals = min(currency.decimals, 6)
    let threshold = decimals < 4 ? "0.01" : "0.0001"
    if amount < (decimals < 4 ? 0.01 : 0.0001) {
      // alignment 'right' currencies (RUB) put the symbol after the value.
      return currency.code == "RUB" ? "<\(threshold)\(currency.symbol)" : "<\(currency.symbol)\(threshold)"
    }
    return AmountFormatting.nativeDisplay(Decimal(amount), currency: currency)
  }
}

// MARK: - Panel

/// ```swift
/// .fullScreenCover(item: $revokeRequest) { request in
///   RevokeDelegationPanel(request: request, networks: networksByID, service: revokeService, gas: gasSource)
///     .presentationBackground(.clear)
/// }
/// ```
struct RevokeDelegationPanel: View {
  let networks: [Int: BackendNetwork]
  var nativeCurrency: NativeCurrency = .selected
  @State private var model: RevokeDelegationModel
  @State private var dragOffset: CGFloat = 0
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme

  init(request: RevokeDelegationRequest, networks: [Int: BackendNetwork], nativeCurrency: NativeCurrency = .selected,
       service: any DelegationRevokeService, gas: any DelegationGasSource) {
    self.networks = networks
    self.nativeCurrency = nativeCurrency
    _model = State(initialValue: RevokeDelegationModel(request: request, service: service, gas: gas))
  }

  private static let defaultGradient = [RColor.Delegation.lockBlue, RColor.Delegation.lockPurple]
  private static let darkNavy = RColor.Delegation.lockNavy

  private var chainName: String {
    guard let chainId = model.chainId else { return "" }
    return networks[chainId]?.label.nonEmpty ?? "Chain \(chainId)"
  }

  /// Gas fee display with the $0.01 floor (:167-176); nil while revoking.
  private var gasFeeDisplay: String? {
    guard model.chainId != nil, model.status != .revoking else { return nil }
    guard let amount = model.latestGas?.quote.estimatedFeeNative, amount.isFinite else { return L.t("swap.loading") }
    return DelegationFeeFormat.nativeDisplay(amount, currency: nativeCurrency)
  }

  var body: some View {
    GeometryReader { geometry in
      ZStack(alignment: .bottom) {
        RColor.shellBlackAlpha0_7
          .ignoresSafeArea()
          .contentShape(Rectangle())
          .onTapGesture { dismiss() }
          .accessibilityLabel("Dismiss")
          .accessibilityAddTraits(.isButton)
        panel
          .offset(y: max(dragOffset, 0))
          .padding(.horizontal, 8)
          .padding(.bottom, max(geometry.safeAreaInsets.bottom, 8)) // PANEL_BOTTOM_OFFSET
      }
      .ignoresSafeArea()
      .simultaneousGesture(DragGesture(minimumDistance: 10)
        .onChanged { dragOffset = $0.translation.height }
        .onEnded { value in
          if value.translation.height > 60 || value.predictedEndTranslation.height > 200 { dismiss() }
          else { withAnimation(.spring(response: 0.3, dampingFraction: 1)) { dragOffset = 0 } }
        })
    }
    .task(id: model.chainId) {
      guard let chainId = model.chainId else { return }
      await model.observeGas(chainId: chainId)
    }
  }

  // MARK: Panel

  private var panel: some View {
    let status = model.status
    let reason = model.request.revokeReason
    let content = RevokeSheetContent(reason: reason, chainName: chainName)
    let isReady = status == .ready
    let isProcessing = status == .revoking
    let isError = status == .recoverableError
    let isSuccess = status == .success
    let isCriticalBackendAlert = reason == .alertVulnerability || reason == .alertBug
    let buttonBackground = isSuccess ? Color.green60 : isError ? Color.red60 : content.accentColor
    let useDefaultButtonGradient = !isSuccess && !isError && !isCriticalBackendAlert
    let iconColors: [Color] = isError || isCriticalBackendAlert
      ? [.red60, .red80, Self.darkNavy]
      : isSuccess ? [.green60, .green80, Self.darkNavy] : Self.defaultGradient
    let buttonLabel: String = {
      switch status {
      case .ready: return content.buttonLabel
      case .revoking: return L.t("wallet.delegations.revoke_panel.revoking")
      case .success: return L.t("wallet.delegations.revoke_panel.done")
      case .recoverableError: return L.t("wallet.delegations.revoke_panel.try_again")
      default: return content.buttonLabel
      }
    }()

    return VStack(spacing: 0) {
      // Header
      VStack(spacing: 0) {
        icon(colors: iconColors, symbol: isSuccess ? "􀆅" : isError ? "􀇿" : "􀎡")
        RText(content.title, .heading26, weight: .heavy, token: .label, align: .center)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 24)
        RText(content.subtitle, .body17, weight: .semibold, token: .labelSecondary, align: .center)
          .fixedSize(horizontal: false, vertical: true)
          .frame(width: 295)
          .padding(.top, 24)
      }
      .padding(.top, 44).padding(.horizontal, 20)

      // Separator (thickness 2, separatorTertiary)
      Rectangle().rainbowForeground(.separatorTertiary).frame(height: 2)
        .clipShape(Capsule())
        .padding(.top, 24).padding(.horizontal, 20)

      // Action button
      ZStack {
        if useDefaultButtonGradient {
          Capsule()
            .fill(LinearGradient(colors: Self.defaultGradient, startPoint: UnitPoint(x: 0, y: 1), endPoint: UnitPoint(x: 1, y: 0)))
            .frame(height: 48)
            .allowsHitTesting(false)
        }
        DelegationHoldToActivateButton(
          backgroundColor: useDefaultButtonGradient ? .clear : buttonBackground,
          disabledBackgroundColor: buttonBackground.opacity(0.2),
          disabled: isProcessing,
          isProcessing: isProcessing,
          label: buttonLabel,
          processingLabel: buttonLabel,
          showBiometryIcon: isReady,
          isHardwareWallet: model.request.account.ledgerDeviceID != nil,
          height: 48,
          textColor: .white,
          borderColor: RColor.shellWhiteAlpha0_08,
          borderWidth: 1,
          accessibilityID: "revoke-delegation-button"
        ) { handleButtonPress() }
      }
      .frame(height: 48)
      .padding(.top, 24).padding(.horizontal, 20)

      // Gas fee preview
      HStack(spacing: 4) {
        RText("􀵟", RainbowType(size: 13, lineHeight: 13, tracking: 0, weight: .heavy), token: .labelTertiary)
        gasFeeText
      }
      .frame(maxWidth: .infinity)
      .padding(.vertical, 24)
      .accessibilityElement(children: .combine)
    }
    .frame(maxWidth: .infinity)
    .background(RColor.listPanelBackground, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
    .overlay { if colorScheme == .dark { panelBorders } }
    .overlay(alignment: .top) {
      Capsule()
        .fill(colorScheme == .dark ? RColor.cashGrabberP3Dark : RColor.cashGrabberP3Light)
        .frame(width: 36, height: 5)
        .padding(.top, 14)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    .animation(.easeInOut(duration: 0.15), value: status)
  }

  /// Dark mode only (PanelSheet.tsx:73-97): outer 2/3 border black@0.4, inner THICK_BORDER_WIDTH (4/3) separatorSecondary.
  private var panelBorders: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 42, style: .continuous).strokeBorder(RColor.shellBlackAlpha0_4, lineWidth: 2.0 / 3)
      RoundedRectangle(cornerRadius: 42 - 2.0 / 3, style: .continuous).strokeBorder(RColor.separatorSecondary, lineWidth: 4.0 / 3)
        .padding(2.0 / 3)
    }
    .allowsHitTesting(false)
  }

  private func icon(colors: [Color], symbol: String) -> some View {
    let borderWidth: CGFloat = 1.926
    return ZStack {
      LinearGradient(colors: colors, startPoint: UnitPoint(x: 0, y: 1), endPoint: UnitPoint(x: 1, y: 0))
        .padding(borderWidth)
      RText(symbol, RainbowType(size: 20, lineHeight: 20, tracking: 0, weight: .heavy), color: .white)
        .shadow(color: RColor.shellBlackAlpha0_15, radius: 5.778 / 2, x: 0, y: 2.167)
      RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(RColor.shellWhiteAlpha0_1, lineWidth: borderWidth)
    }
    .frame(width: 52, height: 52)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .accessibilityHidden(true)
  }

  private var gasFeeText: some View {
    let suffix = L.t("wallet.delegations.revoke_panel.gas_fee", ["chainName": chainName])
    let font13Bold = Font.custom(RainbowWeight.bold.rawValue, size: 13)
    let font13Semibold = Font.custom(RainbowWeight.semibold.rawValue, size: 13)
    return Group {
      if let gasFeeDisplay {
        Text(gasFeeDisplay).font(font13Bold).tracking(0.51).foregroundColor(RColor.labelTertiary)
          + Text(" \(suffix)").font(font13Semibold).tracking(0.51).foregroundColor(RColor.labelQuaternary)
      } else {
        Text(suffix).font(font13Bold).tracking(0.51).foregroundColor(RColor.labelTertiary)
      }
    }
    .multilineTextAlignment(.center)
  }

  /// handleButtonPress (:306-312): ready / recoverableError → revoke; anything else closes.
  private func handleButtonPress() {
    if model.status == .ready || model.status == .recoverableError {
      let close = { dismiss() }
      Task { await model.revoke(goBack: close) }
    } else {
      dismiss()
    }
  }
}

private extension String {
  var nonEmpty: String? { isEmpty ? nil : self }
}
