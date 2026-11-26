// Port of src/features/delegation/screens/RevokeDelegationPanel.tsx.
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

// MARK: - Statuses (RevokeDelegationPanel.tsx:32-39)

enum RevokeStatus {
  case notReady          // preparing the data necessary to revoke
  case ready             // ready to revoke state
  case revoking          // user has pressed the revoke button
  case pending           // revoke has been submitted but we don't have a tx hash
  case success           // revoke has been submitted and we have a tx hash
  case recoverableError  // revoke or auth has failed, can try again
  case unrecoverableError // revoke has failed, unrecoverable error
}

// MARK: - Service boundaries

/// `delegation.revoke` for one chain: signs the zero-address EIP-7702 authorization, pays gas from the wallet, uses the next
/// pending nonce, and retries with a 96_000 gas limit when only the intrinsic-gas estimate fails (RN `REVOKE_ESTIMATE_FALLBACK_GAS_LIMIT`,
/// :52,208-239). Fees are decimal wei strings. Returns the transaction hash. Throws when the wallet is not a software signer.
/// Wire with `DelegationExecutionRevokeService` (DelegationLiveServices.swift).
protocol DelegationRevokeService {
  @MainActor func revoke(account: Account, chainId: Int, maxFeePerGas: String, maxPriorityFeePerGas: String) async throws -> String
}

/// `selectedGasFee` of `useGas` for one chain.
struct DelegationGasQuote: Equatable {
  /// `selectedGasFee.gasFee.estimatedFee.native.value.amount` in the native currency; nil while it is not finite.
  let estimatedFeeNative: Double?
  /// `getRevokeTransactionGasOptions` (:121-131): present only for EIP-1559 fees, `maxFeePerGas = maxBaseFee + tip`, wei.
  let eip1559: (maxFeePerGas: Decimal, maxPriorityFeePerGas: Decimal)?

  static func == (lhs: DelegationGasQuote, rhs: DelegationGasQuote) -> Bool {
    lhs.estimatedFeeNative == rhs.estimatedFeeNative && lhs.eip1559?.maxFeePerGas == rhs.eip1559?.maxFeePerGas
      && lhs.eip1559?.maxPriorityFeePerGas == rhs.eip1559?.maxPriorityFeePerGas
  }
}

/// `startPollingGasFees(chainId)` / `stopPollingGasFees()`: the stream polls while it is being iterated and stops when the
/// consuming task is cancelled. Each element is the new `selectedGasFee`.
protocol DelegationGasSource {
  func quotes(chainId: Int) -> AsyncStream<DelegationGasQuote>
}

enum DelegationRevokeError: LocalizedError {
  case gasOptionsTimeout
  var errorDescription: String? { "Timed out waiting for revoke gas options" }
}

// MARK: - State holder (the component's refs and state)

@MainActor @Observable
final class RevokeDelegationModel {
  nonisolated static let successDelay: Duration = .milliseconds(2000)        // REVOKE_SUCCESS_DELAY_MS
  nonisolated static let gasWaitTimeout: Duration = .milliseconds(15_000)    // REVOKE_GAS_WAIT_TIMEOUT_MS

  let request: RevokeDelegationRequest
  private(set) var status: RevokeStatus = .ready
  /// `pendingDelegationsRef`: shrinks to the failed ones after a partial failure so "Try Again" only retries those.
  private(set) var pending: [DelegationToRevoke]
  private(set) var latestGas: (chainId: Int, quote: DelegationGasQuote)?
  @ObservationIgnored private let service: any DelegationRevokeService
  @ObservationIgnored private let gas: any DelegationGasSource

  init(request: RevokeDelegationRequest, service: any DelegationRevokeService, gas: any DelegationGasSource) {
    self.request = request
    self.service = service
    self.gas = gas
    pending = request.delegationsToRevoke
  }

  var chainId: Int? { pending.first?.chainId }

  /// useEffect: start polling for the current chain, stop on change / unmount (:158-165). Call from `.task(id: chainId)`.
  func observeGas(chainId: Int) async {
    for await quote in gas.quotes(chainId: chainId) {
      if Task.isCancelled { return }
      latestGas = (chainId, quote)
    }
  }

  /// waitForRevokeGasOptions (:133-178).
  private func waitForGasOptions(chainId: Int) async throws -> (maxFeePerGas: Decimal, maxPriorityFeePerGas: Decimal) {
    if let latestGas, latestGas.chainId == chainId, let options = latestGas.quote.eip1559 { return options }
    let stream = gas.quotes(chainId: chainId)
    return try await withThrowingTaskGroup(of: (maxFeePerGas: Decimal, maxPriorityFeePerGas: Decimal).self) { group in
      group.addTask {
        for await quote in stream {
          if let options = quote.eip1559 { return options }
        }
        throw DelegationRevokeError.gasOptionsTimeout
      }
      group.addTask {
        try await Task.sleep(for: Self.gasWaitTimeout)
        throw DelegationRevokeError.gasOptionsTimeout
      }
      defer { group.cancelAll() }
      guard let first = try await group.next() else { throw DelegationRevokeError.gasOptionsTimeout }
      return first
    }
  }

  private static func wei(_ value: Decimal) -> String {
    AmountFormatting.plainString(AmountFormatting.round(value, places: 0))
  }

  /// handleRevoke (:196-258).
  func revoke(goBack: @escaping () -> Void) async {
    let snapshot = pending
    if snapshot.isEmpty {
      goBack()
      return
    }
    status = .revoking

    var failed: [DelegationToRevoke] = []
    for item in snapshot {
      do {
        let options = try await waitForGasOptions(chainId: item.chainId)
        let hash = try await service.revoke(
          account: request.account, chainId: item.chainId,
          maxFeePerGas: Self.wei(options.maxFeePerGas), maxPriorityFeePerGas: Self.wei(options.maxPriorityFeePerGas))
        Log.info("Delegation removed successfully hash=\(hash) chainId=\(item.chainId)")
      } catch {
        failed.append(item)
        Log.error("Failed to revoke delegation chainId=\(item.chainId) message=\(error.localizedDescription)")
      }
    }

    if !failed.isEmpty {
      pending = failed
      UINotificationFeedbackGenerator().notificationOccurred(.error)
      status = .recoverableError
      return
    }

    UINotificationFeedbackGenerator().notificationOccurred(.success)
    status = .success

    let onSuccess = request.onSuccess
    Task { @MainActor in
      try? await Task.sleep(for: Self.successDelay)
      onSuccess?()
      goBack()
    }
  }
}

// MARK: - Sheet content (:64-119)

private struct RevokeSheetContent {
  let title: String
  let subtitle: String
  let buttonLabel: String
  let accentColor: Color

  private static let defaultAccent = Color(hex: 0xB724AD) // DEFAULT_LOCK_ACCENT_COLOR = DEFAULT_LOCK_GRADIENT_COLORS[1]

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

  private static let defaultGradient = [Color(hex: 0x3B7FFF), Color(hex: 0xB724AD)]
  private static let darkNavy = Color(hex: 0x19002D)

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
        Color.black.opacity(0.7)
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
        icon(colors: iconColors, symbol: isSuccess ? "checkmark" : isError ? "exclamationmark.triangle.fill" : "lock.fill")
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
          borderColor: Color.white.opacity(0.08),
          borderWidth: 1,
          accessibilityID: "revoke-delegation-button"
        ) { handleButtonPress() }
      }
      .frame(height: 48)
      .padding(.top, 24).padding(.horizontal, 20)

      // Gas fee preview
      HStack(spacing: 4) {
        Image(systemName: "fuelpump.fill").font(.system(size: 13, weight: .heavy)).rainbowForeground(.labelTertiary)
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
        .fill(colorScheme == .dark ? Color(hex: 0xF5F8FF).opacity(0.3) : Color(hex: 0x3B4253).opacity(0.3))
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
      RoundedRectangle(cornerRadius: 42, style: .continuous).strokeBorder(Color.black.opacity(0.4), lineWidth: 2.0 / 3)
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
      Image(systemName: symbol)
        .font(.system(size: 20, weight: .heavy))
        .foregroundStyle(.white)
        .shadow(color: Color.black.opacity(0.15), radius: 5.778 / 2, x: 0, y: 2.167)
      RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: borderWidth)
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
